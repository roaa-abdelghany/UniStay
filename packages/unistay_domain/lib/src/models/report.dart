import 'json_utils.dart';
import 'review.dart';

/// A student's report against a listing, reviewed by an admin.
class Report {
  const Report({
    required this.id,
    required this.propertyId,
    required this.propertyTitle,
    required this.landlordId,
    required this.reporterId,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String propertyId;
  final String propertyTitle;
  final String landlordId;
  final String reporterId;
  final String reason;

  /// `open`, `resolved` or `dismissed`.
  final String status;
  final int createdAt;

  bool get isOpen => status == 'open';

  /// One report per student per listing: the doc id is derived from both ids.
  static String idFor(String propertyId, String reporterId) => '${propertyId}__$reporterId';

  Map<String, dynamic> toMap() => {
        'propertyId': propertyId,
        'propertyTitle': propertyTitle,
        'landlordId': landlordId,
        'reporterId': reporterId,
        'reason': reason,
        'status': status,
        'createdAt': createdAt,
      };

  factory Report.fromMap(String id, Map<String, dynamic> m) => Report(
        id: id,
        propertyId: readString(m['propertyId']),
        propertyTitle: readString(m['propertyTitle']),
        landlordId: readString(m['landlordId']),
        reporterId: readString(m['reporterId']),
        reason: readString(m['reason']),
        status: readString(m['status'], 'open'),
        createdAt: readMillis(m['createdAt']),
      );
}

/// A report about one received chat message, reviewed by an admin (`messageReports/{messageId}__{reporterId}`).
class MessageReport {
  const MessageReport({
    required this.id,
    required this.messageId,
    required this.reporterId,
    required this.senderId,
    required this.text,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  /// The document id, `messageId__reporterId`.
  final String id;
  final String messageId;
  final String reporterId;

  /// The author of the reported message.
  final String senderId;

  /// The message text as it was stored when reported.
  final String text;
  final String reason;

  /// `open`, `resolved` or `dismissed`.
  final String status;
  final int createdAt;

  /// One report per reporter per message: the doc id is derived from both ids.
  static String idFor(String messageId, String reporterId) => '${messageId}__$reporterId';

  Map<String, dynamic> toMap() => {
        'messageId': messageId,
        'reporterId': reporterId,
        'senderId': senderId,
        'text': text,
        'reason': reason,
        'status': status,
        'createdAt': createdAt,
      };

  factory MessageReport.fromMap(String id, Map<String, dynamic> m) => MessageReport(
        id: id,
        messageId: readString(m['messageId']),
        reporterId: readString(m['reporterId']),
        senderId: readString(m['senderId']),
        text: readString(m['text']),
        reason: readString(m['reason']),
        status: readString(m['status'], 'open'),
        createdAt: readMillis(m['createdAt']),
      );
}

/// A report about one review, handled by an admin (`reviewReports/{reviewId}__{reporterId}`). The
/// server removes it with its review or listing.
class ReviewReport {
  const ReviewReport({
    required this.id,
    required this.reviewId,
    required this.propertyId,
    required this.authorId,
    required this.reporterId,
    required this.text,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  /// The document id, `reviewId__reporterId`.
  final String id;
  final String reviewId;
  final String propertyId;

  /// The author of the reported review.
  final String authorId;
  final String reporterId;

  /// The review's comment as it was stored when reported.
  final String text;
  final String reason;

  /// `open` or `resolved`.
  final String status;
  final int createdAt;

  bool get isOpen => status == 'open';

  /// One report per reporter per review: the doc id is derived from both ids.
  static String idFor(String reviewId, String reporterId) => '${reviewId}__$reporterId';

  /// Whether [review], stored under [reviewId] now, is still the one that was reported: a deleted
  /// review's id is taken again by its author's next one.
  bool isAbout(Review review) => review.id == reviewId && review.userId == authorId && review.comment == text;

  Map<String, dynamic> toMap() => {
        'reviewId': reviewId,
        'propertyId': propertyId,
        'authorId': authorId,
        'reporterId': reporterId,
        'text': text,
        'reason': reason,
        'status': status,
        'createdAt': createdAt,
      };

  factory ReviewReport.fromMap(String id, Map<String, dynamic> m) => ReviewReport(
        id: id,
        reviewId: readString(m['reviewId']),
        propertyId: readString(m['propertyId']),
        authorId: readString(m['authorId']),
        reporterId: readString(m['reporterId']),
        text: readString(m['text']),
        reason: readString(m['reason']),
        status: readString(m['status'], 'open'),
        createdAt: readMillis(m['createdAt']),
      );
}

/// A report about a booking or visit request, filed by one of its two parties and handled by an
/// admin (`bookingReports/{bookingId}__{reporterId}`). The request's parties, listing and notes are
/// copied as they were stored then.
class BookingReport {
  const BookingReport({
    required this.id,
    required this.bookingId,
    required this.propertyId,
    required this.propertyTitle,
    required this.studentId,
    required this.landlordId,
    required this.reporterId,
    required this.text,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  /// The document id, `bookingId__reporterId`.
  final String id;
  final String bookingId;
  final String propertyId;
  final String propertyTitle;
  final String studentId;
  final String landlordId;
  final String reporterId;

  /// The request's notes, '' when it had none. Kept when the student's account is deleted: it is
  /// what an administrator acts on.
  final String text;
  final String reason;

  /// `open`, `resolved` or `dismissed`.
  final String status;
  final int createdAt;

  bool get isOpen => status == 'open';

  /// The other party of the request: the one reported.
  String get reportedId => reporterId == studentId ? landlordId : studentId;

  /// One report per reporter per request: the doc id is derived from both ids.
  static String idFor(String bookingId, String reporterId) => '${bookingId}__$reporterId';

  Map<String, dynamic> toMap() => {
        'bookingId': bookingId,
        'propertyId': propertyId,
        'propertyTitle': propertyTitle,
        'studentId': studentId,
        'landlordId': landlordId,
        'reporterId': reporterId,
        'text': text,
        'reason': reason,
        'status': status,
        'createdAt': createdAt,
      };

  factory BookingReport.fromMap(String id, Map<String, dynamic> m) => BookingReport(
        id: id,
        bookingId: readString(m['bookingId']),
        propertyId: readString(m['propertyId']),
        propertyTitle: readString(m['propertyTitle']),
        studentId: readString(m['studentId']),
        landlordId: readString(m['landlordId']),
        reporterId: readString(m['reporterId']),
        text: readString(m['text']),
        reason: readString(m['reason']),
        status: readString(m['status'], 'open'),
        createdAt: readMillis(m['createdAt']),
      );
}
