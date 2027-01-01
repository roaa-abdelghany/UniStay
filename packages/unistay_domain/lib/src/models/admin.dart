import '../enums.dart';
import '../logic/daily_series.dart';
import 'booking.dart';
import 'json_utils.dart';
import 'property.dart';
import 'review.dart';
import 'report.dart';
import 'user_profile.dart';

/// Where an account stands in the administrator's approval process. `none` means no record exists.
/// `expired` is an approval that ran out: the daily job writes it, never an administrator.
enum VerificationStatus {
  none('none'),
  pending('pending'),
  approved('approved'),
  resubmit('resubmit'),
  rejected('rejected'),
  revoked('revoked'),
  expired('expired');

  const VerificationStatus(this.value);
  final String value;

  static VerificationStatus fromValue(String? v) => VerificationStatus.values
      .firstWhere((e) => e.value == v, orElse: () => VerificationStatus.none);

  /// The decisions an administrator may take from this status.
  List<VerificationStatus> get decisions => switch (this) {
    VerificationStatus.none => const [VerificationStatus.approved],
    VerificationStatus.pending => const [
      VerificationStatus.approved,
      VerificationStatus.resubmit,
      VerificationStatus.rejected,
    ],
    VerificationStatus.approved => const [VerificationStatus.revoked],
    VerificationStatus.resubmit => const [
      VerificationStatus.approved,
      VerificationStatus.rejected,
    ],
    VerificationStatus.rejected => const [VerificationStatus.approved],
    VerificationStatus.revoked => const [VerificationStatus.approved],
    VerificationStatus.expired => const [VerificationStatus.approved],
  };

  /// Decisions that take something away must say why.
  bool get needsNote =>
      this == VerificationStatus.resubmit ||
      this == VerificationStatus.rejected ||
      this == VerificationStatus.revoked;

  /// Whether the account may send documents from this status: it never has, it was asked to send
  /// new ones or turned down, or its approval ran out.
  bool get canSubmit =>
      this == VerificationStatus.none ||
      this == VerificationStatus.resubmit ||
      this == VerificationStatus.rejected ||
      this == VerificationStatus.expired;

  /// Whether a landlord's listings are hidden from students while their record has this status
  /// (`HIDING_STATUSES` in `functions/lib/visibility.js`). Never having been approved hides nothing.
  bool get hidesListings =>
      this == VerificationStatus.revoked || this == VerificationStatus.expired;
}

/// Why a landlord's listings are hidden from students.
enum HiddenReason {
  suspended,
  revoked,
  expired;

  /// The reasons that hold for an account with these records: the suspension, what became of the
  /// approval, or both.
  static List<HiddenReason> of({
    required bool isSuspended,
    required VerificationStatus status,
  }) => [
    if (isSuspended) HiddenReason.suspended,
    if (status.hidesListings)
      status == VerificationStatus.expired
          ? HiddenReason.expired
          : HiddenReason.revoked,
  ];
}

/// What a submitted document shows. Its [value] starts the file's name, so an administrator can
/// tell the documents apart.
enum VerificationDocumentKind {
  enrolment('enrolment'),
  studentId('student-id'),
  nationalId('national-id'),
  rightToRent('right-to-rent');

  const VerificationDocumentKind(this.value);
  final String value;

  /// The kinds an account of [role] is asked for.
  static List<VerificationDocumentKind> forRole(UserRole role) =>
      switch (role) {
        UserRole.student => const [enrolment, studentId],
        UserRole.landlord => const [nationalId, rightToRent],
      };

  /// Whether documents of these [kinds] are enough: a student proves enrolment or shows a student
  /// ID; a landlord shows both a national ID and the right to rent the property out.
  static bool complete(
    UserRole role,
    Iterable<VerificationDocumentKind> kinds,
  ) {
    final asked = forRole(role);
    return role == UserRole.student
        ? asked.any(kinds.contains)
        : asked.every(kinds.contains);
  }
}

/// `verifications/{uid}`: an account's identity check, decided by an administrator.
class Verification {
  const Verification({
    required this.userId,
    required this.role,
    required this.status,
    this.fullName = '',
    this.documents = const [],
    this.note = '',
    this.submittedAt = 0,
    this.reviewedAt = 0,
    this.reviewedBy = '',
    this.expiresAt = 0,
  });

  /// A student's approval runs at least this many days (see [approvalEnd]).
  static const minimumApprovalDays = 60;

  /// How long identity documents are kept after a decision; the daily job then deletes them
  /// (`RETENTION_DAYS` in `functions/lib/verification.js`).
  static const documentRetentionDays = 30;

  /// When an approval given at [approvedAt] to an account of [role] ends, in milliseconds: for a
  /// student, the start in Cairo of the next 1 October at least [minimumApprovalDays] days away;
  /// for a landlord 0, which is never. `approvalEnd` in `functions/lib/verification.js` is the same
  /// rule: change both.
  static int approvalEnd(UserRole role, DateTime approvedAt) {
    if (role != UserRole.student) return 0;
    final today = cairoDate(approvedAt);
    var end = DateTime.utc(today.year, DateTime.october);
    if (end.difference(today).inDays < minimumApprovalDays) {
      end = DateTime.utc(today.year + 1, DateTime.october);
    }
    return cairoStartOf(end).millisecondsSinceEpoch;
  }

  /// The most documents one submission may name, and the size each must stay under (the rules).
  static const maxDocuments = 4;
  static const maxDocumentBytes = 8 * 1024 * 1024;

  /// The Storage folder of the documents: `verification_docs/{uid}/{file}`.
  static const documentFolder = 'verification_docs';

  /// Whether [path] names one file directly in [userId]'s own document folder.
  static bool isDocumentPath(String path, String userId) {
    final parts = path.split('/');
    return userId.isNotEmpty &&
        parts.length == 3 &&
        parts[0] == documentFolder &&
        parts[1] == userId &&
        RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9._-]{0,199}$').hasMatch(parts[2]);
  }

  /// What the file at [path] was submitted as, or null when its name does not say.
  static VerificationDocumentKind? kindOf(String path) {
    final name = path.split('/').last;
    for (final kind in VerificationDocumentKind.values) {
      if (name.startsWith('${kind.value}-')) return kind;
    }
    return null;
  }

  final String userId;
  final UserRole role;
  final VerificationStatus status;
  final String fullName;

  /// Storage paths of the documents the account submitted, in its own private folder (see
  /// [isDocumentPath]). A record made only by an administrator may list none, or plain names.
  final List<String> documents;

  /// The administrator's reason, shown to the account.
  final String note;
  final int submittedAt;

  /// When an administrator decided. An approval that expires keeps it.
  final int reviewedAt;

  /// The administrator who decided, or `system` for an approval that expired.
  final String reviewedBy;

  /// When the approval ends, in milliseconds; 0 for never. An expired record keeps it.
  final int expiresAt;

  /// An approval whose end has come by [nowMs] and that the daily job has not marked yet. The
  /// security rules already refuse it.
  bool hasLapsed(int nowMs) =>
      status == VerificationStatus.approved &&
      expiresAt != 0 &&
      expiresAt <= nowMs;

  /// The status that holds at [nowMs]: a lapsed approval counts as expired.
  VerificationStatus statusAt(int nowMs) =>
      hasLapsed(nowMs) ? VerificationStatus.expired : status;

  /// Whether what the account submitted is no longer kept at [nowMs]: the record lists no
  /// document, it was decided on, and the submission is older than [documentRetentionDays]. A
  /// record an administrator made without a submission carries the same time twice: it never had
  /// documents.
  bool documentsDeletedBy(int nowMs) =>
      documents.isEmpty &&
      status != VerificationStatus.none &&
      status != VerificationStatus.pending &&
      reviewedAt > 0 &&
      submittedAt != reviewedAt &&
      nowMs - submittedAt >=
          const Duration(days: documentRetentionDays).inMilliseconds;

  Map<String, dynamic> toMap() => {
    'role': role.value,
    'status': status.value,
    'fullName': fullName,
    'documents': documents,
    'note': note,
    'submittedAt': submittedAt,
    'reviewedAt': reviewedAt,
    'reviewedBy': reviewedBy,
    // Left out when there is none: a submission may not carry the field (the rules).
    if (expiresAt != 0) 'expiresAt': expiresAt,
  };

  factory Verification.fromMap(String id, Map<String, dynamic> m) =>
      Verification(
        userId: id,
        role: UserRole.fromValue(readString(m['role'])),
        status: VerificationStatus.fromValue(readString(m['status'])),
        fullName: readString(m['fullName']),
        documents: readStringList(m['documents']),
        note: readString(m['note']),
        submittedAt: readMillis(m['submittedAt']),
        reviewedAt: readMillis(m['reviewedAt']),
        reviewedBy: readString(m['reviewedBy']),
        expiresAt: readMillis(m['expiresAt']),
      );
}

/// `verificationFlags/{uid}`: the other accounts that have this account's phone number, or one of
/// the documents it submitted. Written by the server (`functions/lib/identity.js`) and read by
/// administrators. It informs the reviewer and blocks nothing; an account sharing neither has none.
class VerificationFlags {
  const VerificationFlags({
    required this.userId,
    this.samePhone = const [],
    this.sameDocument = const [],
    this.samePhoneMore = false,
    this.sameDocumentMore = false,
  });

  final String userId;

  /// The ids of the other accounts with the same phone number.
  final List<String> samePhone;

  /// The ids of the other accounts that submitted one of the same files.
  final List<String> sameDocument;

  /// Each list names a limited number of accounts: there are more than those.
  final bool samePhoneMore;
  final bool sameDocumentMore;

  bool get isEmpty => samePhone.isEmpty && sameDocument.isEmpty;

  factory VerificationFlags.fromMap(String id, Map<String, dynamic> m) =>
      VerificationFlags(
        userId: id,
        samePhone: readStringList(m['samePhone']),
        sameDocument: readStringList(m['sameDocument']),
        samePhoneMore: readBool(m['samePhoneMore']),
        sameDocumentMore: readBool(m['sameDocumentMore']),
      );
}

/// `suspensions/{uid}`: while it exists the account cannot publish, book, review, message or report,
/// and a landlord's listings are hidden from students.
class Suspension {
  const Suspension({
    required this.userId,
    required this.reason,
    required this.adminId,
    required this.createdAt,
  });

  static const maxReasonLength = 500;

  final String userId;
  final String reason;
  final String adminId;
  final int createdAt;

  Map<String, dynamic> toMap() => {
    'reason': reason,
    'adminId': adminId,
    'createdAt': createdAt,
  };

  factory Suspension.fromMap(String id, Map<String, dynamic> m) => Suspension(
    userId: id,
    reason: readString(m['reason']),
    adminId: readString(m['adminId']),
    createdAt: readMillis(m['createdAt']),
  );
}

/// A profile joined with what administrators decided about it.
class AdminUser {
  const AdminUser({required this.profile, this.verification, this.suspension});

  final UserProfile profile;
  final Verification? verification;
  final Suspension? suspension;

  String get id => profile.id;
  VerificationStatus get status =>
      verification?.status ?? VerificationStatus.none;
  bool get isSuspended => suspension != null;
}

/// What an administrator did. Stored by value so the log stays readable.
enum AdminAction {
  verificationApproved('verification_approved'),
  verificationResubmit('verification_resubmit'),
  verificationRejected('verification_rejected'),
  verificationRevoked('verification_revoked'),
  verificationEnforced('verification_enforced'),
  verificationNotEnforced('verification_not_enforced'),
  userSuspended('user_suspended'),
  userRestored('user_restored'),
  listingFeatured('listing_featured'),
  listingUnfeatured('listing_unfeatured'),
  listingDeleted('listing_deleted'),
  listingInspected('listing_inspected'),
  listingInspectionRemoved('listing_inspection_removed'),
  bookingDeleted('booking_deleted'),
  reviewDeleted('review_deleted'),
  reportResolved('report_resolved'),
  messageDeleted('message_deleted'),
  messageReportDismissed('message_report_dismissed'),
  reviewReportDismissed('review_report_dismissed'),
  bookingReportDismissed('booking_report_dismissed'),
  unknown('unknown');

  const AdminAction(this.value);
  final String value;

  static AdminAction fromValue(String? v) => AdminAction.values.firstWhere(
    (e) => e.value == v,
    orElse: () => AdminAction.unknown,
  );
}

/// `adminLog/{id}`: one write-once record per administrator action.
class AdminLogEntry {
  const AdminLogEntry({
    this.id = '',
    required this.adminId,
    required this.action,
    required this.targetId,
    this.summary = '',
    required this.createdAt,
  });

  static const maxSummaryLength = 300;

  final String id;
  final String adminId;
  final AdminAction action;
  final String targetId;

  /// What was acted on, in the administrator's words or the target's title.
  final String summary;
  final int createdAt;

  Map<String, dynamic> toMap() => {
    'adminId': adminId,
    'action': action.value,
    'targetId': targetId,
    'summary': summary.length > maxSummaryLength
        ? summary.substring(0, maxSummaryLength)
        : summary,
    'createdAt': createdAt,
  };

  factory AdminLogEntry.fromMap(String id, Map<String, dynamic> m) =>
      AdminLogEntry(
        id: id,
        adminId: readString(m['adminId']),
        action: AdminAction.fromValue(readString(m['action'])),
        targetId: readString(m['targetId']),
        summary: readString(m['summary']),
        createdAt: readMillis(m['createdAt']),
      );
}

/// Platform numbers behind the dashboard charts and the "needs attention" list.
class AdminBreakdown {
  const AdminBreakdown({
    this.students = 0,
    this.landlords = 0,
    this.suspended = 0,
    this.pendingVerifications = 0,
    this.openListingReports = 0,
    this.openMessageReports = 0,
    this.openReviewReports = 0,
    this.openBookingReports = 0,
    this.featuredListings = 0,
    this.bookingsByStatus = const {},
    this.listingsByAvailability = const {},
    this.listingsByUniversity = const {},
  });

  final int students;
  final int landlords;
  final int suspended;
  final int pendingVerifications;
  final int openListingReports;
  final int openMessageReports;
  final int openReviewReports;
  final int openBookingReports;
  final int featuredListings;
  final Map<BookingStatus, int> bookingsByStatus;
  final Map<AvailabilityStatus, int> listingsByAvailability;
  final Map<String, int> listingsByUniversity;
}

/// The platform totals currently returned by the own-backend admin stats endpoint.
class AdminOverviewStats {
  const AdminOverviewStats({
    required this.students,
    required this.landlords,
    required this.admins,
    required this.suspended,
    required this.listings,
    required this.hiddenListings,
    required this.pausedListings,
    required this.featuredListings,
    required this.bookingsByStatus,
    required this.openReports,
    this.openTickets,
    this.answeredTickets,
  });

  final int students;
  final int landlords;
  final int admins;
  final int suspended;
  final int listings;
  final int hiddenListings;
  final int pausedListings;
  final int featuredListings;
  final Map<BookingStatus, int> bookingsByStatus;
  final int openReports;
  final int? openTickets;
  final int? answeredTickets;

  int get users => students + landlords + admins;
  int get bookings =>
      bookingsByStatus.values.fold(0, (total, count) => total + count);
}

/// Everything on the platform that belongs to, or concerns, one account.
class UserActivity {
  const UserActivity({
    this.listings = const [],
    this.bookings = const [],
    this.reviews = const [],
    this.reports = const [],
  });

  final List<Property> listings;
  final List<Booking> bookings;
  final List<Review> reviews;

  /// Listing reports about this landlord's listings.
  final List<Report> reports;
}
