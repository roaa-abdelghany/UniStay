import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_web_dashboard/app.dart';
import 'package:admin_web_dashboard/screens/login.dart';
import 'package:admin_web_dashboard/screens/overview.dart';
import 'package:admin_web_dashboard/screens/users.dart';
import 'package:admin_web_dashboard/sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
// The saved settings the splash waits for come through the core package.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

// Hand-written fakes. Members a test does not exercise go through noSuchMethod, so an unexpected call fails loudly.

class _FakeAuth implements AuthRepository {
  _FakeAuth({this.uid, this.verified = true});

  final String? uid;

  /// What the account reports as verified; [reloadEmailVerification] returns it too.
  bool verified;
  int signInCalls = 0;
  int verificationEmailsSent = 0;
  String? lastEmail;

  @override
  Stream<String?> authStateChanges() => Stream.value(uid);

  @override
  String? get currentUserId => uid;

  @override
  bool get isEmailVerified => verified;

  @override
  String? get currentEmail => 'admin@unistay.test';

  @override
  Future<void> sendEmailVerification() async => verificationEmailsSent++;

  @override
  Future<bool> reloadEmailVerification() async => verified;

  @override
  Future<void> signInWithoutProfile(
      {required String email, required String password}) async {
    signInCalls++;
    lastEmail = email;
  }

  @override
  Future<void> signOut() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdmin implements AdminRepository {
  _FakeAdmin({this.admin = true});

  final bool admin;
  int isAdminCalls = 0;

  @override
  Future<bool> isAdmin(String uid) async {
    isAdminCalls++;
    return admin;
  }

  @override
  Future<AdminCounts> counts() async => const AdminCounts(
        users: 12,
        properties: 7,
        bookings: 30,
        reviews: 5,
        openReports: 2,
      );

  AdminOverviewStats overview = const AdminOverviewStats(
    students: 9,
    landlords: 3,
    admins: 0,
    suspended: 0,
    listings: 7,
    hiddenListings: 1,
    pausedListings: 2,
    featuredListings: 1,
    bookingsByStatus: {BookingStatus.pending: 20, BookingStatus.accepted: 10},
    openReports: 2,
    openTickets: 3,
    answeredTickets: 4,
  );

  @override
  Future<AdminOverviewStats> overviewStats() async => overview;

  AdminBreakdown stats = const AdminBreakdown(students: 9, landlords: 3);
  List<AdminUser> accounts = const [];
  List<Verification> records = const [];
  List<Booking> requests = const [];
  final entries = <AdminLogEntry>[];
  final decisions = <Verification>[];
  final suspensions = <String, String>{};
  final restored = <String>[];
  final deletedBookings = <String>[];

  /// What [setVerificationEnforced] was asked for, and by whom.
  final enforcements = <(bool, String)>[];

  /// Told each new setting, as the stored one would change.
  void Function(bool)? onEnforce;

  @override
  Future<void> setVerificationEnforced(bool enforced,
      {required String adminId}) async {
    enforcements.add((enforced, adminId));
    onEnforce?.call(enforced);
  }

  /// What [setInspection] was asked to save, and by whom.
  final inspections = <(String, Inspection?, String)>[];

  /// When set, [setInspection] refuses with it.
  Object? inspectionFailure;

  @override
  Future<void> setInspection(Property listing, Inspection? inspection,
      {required String adminId}) async {
    if (inspectionFailure != null) throw inspectionFailure!;
    inspections.add((listing.id, inspection, adminId));
  }

  @override
  Future<AdminBreakdown> breakdown() async => stats;

  @override
  Future<List<AdminUser>> users({int limit = 500, String query = ''}) async =>
      accounts
          .where((u) => [u.profile.name, u.profile.email, u.profile.phone]
              .join(' ')
              .toLowerCase()
              .contains(query.trim().toLowerCase()))
          .take(limit)
          .toList();

  /// The ids [names] was asked about, call by call.
  final namesAsked = <Set<String>>[];

  @override
  Future<Map<String, String>> names(Iterable<String> ids) async {
    namesAsked.add(ids.toSet());
    return {
      for (final account in accounts)
        if (ids.contains(account.id)) account.id: account.profile.name,
    };
  }

  /// What [activityFor] answers for every account.
  UserActivity activity = const UserActivity();

  @override
  Future<UserActivity> activityFor(AdminUser user) async => activity;

  /// The queries asked, as the status (null for all) and the limit.
  final verificationQueries = <(VerificationStatus?, int)>[];
  final _recordChanges = StreamController<void>.broadcast();

  /// Replaces the stored records, as another account or a function would.
  void setRecords(List<Verification> next) {
    records = next;
    _recordChanges.add(null);
  }

  /// Answers as the server does: one status or all, pending oldest first and the rest newest first.
  @override
  Stream<List<Verification>> watchVerifications(
      {VerificationStatus? status,
      int limit = PageSizes.verifications}) async* {
    verificationQueries.add((status, limit));
    List<Verification> query() {
      final found = [
        for (final v in records)
          if (status == null || v.status == status) v,
      ]..sort((a, b) => status == VerificationStatus.pending
          ? a.submittedAt.compareTo(b.submittedAt)
          : b.submittedAt.compareTo(a.submittedAt));
      return found.take(limit).toList();
    }

    yield query();
    yield* _recordChanges.stream.map((_) => query());
  }

  @override
  Future<Map<VerificationStatus, int>> verificationCounts() async => {
        for (final s in VerificationStatus.values)
          if (s != VerificationStatus.none)
            s: records.where((v) => v.status == s).length,
      };

  /// The warnings by account id; an account without any has none stored.
  Map<String, VerificationFlags> flags = {};

  /// When set, [watchVerificationFlags] fails with it.
  Object? flagsFailure;

  /// How often [user] fails before it answers.
  int userFailures = 0;

  @override
  Stream<VerificationFlags?> watchVerificationFlags(String userId) =>
      flagsFailure == null
          ? Stream.value(flags[userId])
          : Stream.error(flagsFailure!);

  @override
  Future<AdminUser?> user(String userId) async {
    if (userFailures > 0) {
      userFailures--;
      throw StateError('unavailable');
    }
    return accounts.where((u) => u.id == userId).firstOrNull;
  }

  @override
  Future<void> setVerification(Verification verification,
          {required String adminId}) async =>
      decisions.add(verification);

  @override
  Future<void> suspend(String userId,
          {required String reason,
          required String adminId,
          String summary = ''}) async =>
      suspensions[userId] = reason;

  @override
  Future<void> restore(String userId,
          {required String adminId, String summary = ''}) async =>
      restored.add(userId);

  @override
  Future<List<Booking>> bookings({int limit = 200}) async => requests;

  @override
  Future<void> deleteBooking(Booking booking,
          {required String adminId}) async =>
      deletedBookings.add(booking.id);

  @override
  Stream<List<AdminLogEntry>> watchLog({int limit = 100}) =>
      Stream.value(entries);

  @override
  Future<void> log(AdminLogEntry entry) async => entries.add(entry);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers each report query as the server does: its statuses, newest first, at most the limit.
class _FakeReports implements ReportRepository {
  _FakeReports(
      {List<Report>? listings,
      this.messages = const [],
      this.reviews = const [],
      this.requests = const []})
      : listings = listings ?? [report];

  final List<Report> listings;
  final List<MessageReport> messages;
  final List<ReviewReport> reviews;

  final resolved = <String>[];
  final resolvedReviews = <String>[];
  final List<BookingReport> requests;
  final resolvedRequests = <String>[];
  final dismissedRequests = <String>[];

  @override
  Stream<List<BookingReport>> watchOpenBookings(
          {int limit = PageSizes.reports}) =>
      _query('openBookings', limit, requests.where((r) => r.isOpen),
          (r) => r.createdAt);

  @override
  Stream<List<BookingReport>> watchClosedBookings(
          {int limit = PageSizes.resolvedReports}) =>
      _query('closedBookings', limit, requests.where((r) => !r.isOpen),
          (r) => r.createdAt);

  @override
  Future<void> resolveBooking(String reportId) async =>
      resolvedRequests.add(reportId);

  @override
  Future<void> dismissBooking(String reportId) async =>
      dismissedRequests.add(reportId);

  /// The queries asked, as the query's name and its limit.
  final queries = <(String, int)>[];

  static final report = Report(
    id: 'listing-1__student-1',
    propertyId: 'listing-1',
    propertyTitle: 'Sunrise Residence',
    landlordId: 'landlord-1',
    reporterId: 'student-1',
    reason: 'Misleading photos',
    status: 'open',
    createdAt: DateTime(2026, 11, 20).millisecondsSinceEpoch,
  );

  Stream<List<T>> _query<T>(
      String name, int limit, Iterable<T> found, int Function(T) createdAt) {
    queries.add((name, limit));
    final sorted = found.toList()
      ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
    return Stream.value(sorted.take(limit).toList());
  }

  @override
  Stream<List<Report>> watchOpen({int limit = PageSizes.reports}) => _query(
      'open', limit, listings.where((r) => r.isOpen), (r) => r.createdAt);

  @override
  Stream<List<Report>> watchResolved({int limit = PageSizes.resolvedReports}) =>
      _query('resolved', limit, listings.where((r) => !r.isOpen),
          (r) => r.createdAt);

  @override
  Stream<List<MessageReport>> watchOpenMessages(
          {int limit = PageSizes.reports}) =>
      _query('openMessages', limit, messages.where((r) => r.status == 'open'),
          (r) => r.createdAt);

  @override
  Stream<List<MessageReport>> watchClosedMessages(
          {int limit = PageSizes.resolvedReports}) =>
      _query('closedMessages', limit, messages.where((r) => r.status != 'open'),
          (r) => r.createdAt);

  @override
  Stream<List<ReviewReport>> watchOpenReviews(
          {int limit = PageSizes.reports}) =>
      _query('openReviews', limit, reviews.where((r) => r.isOpen),
          (r) => r.createdAt);

  @override
  Stream<List<ReviewReport>> watchResolvedReviews(
          {int limit = PageSizes.resolvedReports}) =>
      _query('resolvedReviews', limit, reviews.where((r) => !r.isOpen),
          (r) => r.createdAt);

  @override
  Future<void> resolve(String reportId) async => resolved.add(reportId);

  @override
  Future<void> resolveReview(String reportId) async =>
      resolvedReviews.add(reportId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A listing report and a message report numbered by age: the higher, the newer.
Report _listingReport(int i, String status) => Report(
      id: 'listing-$i',
      propertyId: 'listing-$i',
      propertyTitle: 'Listing $i',
      landlordId: 'landlord-1',
      reporterId: 'student-1',
      reason: 'Misleading photos',
      status: status,
      createdAt: i,
    );

MessageReport _messageReport(int i, String status) => MessageReport(
      id: 'message-$i',
      messageId: 'message-$i',
      reporterId: 'student-1',
      senderId: 'landlord-1',
      text: 'Message $i',
      reason: 'Spam or scam',
      status: status,
      createdAt: i,
    );

const _review = Review(
  id: 'listing-1__student-2',
  propertyId: 'listing-1',
  userId: 'student-2',
  userName: 'Rude Student',
  rating: 1,
  categories: ReviewCategories.uniform(1),
  comment: 'Awful people.',
  createdAt: 5,
);

ReviewReport _reviewReport({
  String id = 'listing-1__student-2__landlord-1',
  String status = 'open',
  int createdAt = 10,
  String? text,
}) =>
    ReviewReport(
      id: id,
      reviewId: _review.id,
      propertyId: _review.propertyId,
      authorId: _review.userId,
      reporterId: 'landlord-1',
      text: text ?? _review.comment,
      reason: 'Abusive or offensive review',
      status: status,
      createdAt: createdAt,
    );

Property _listing({
  String title = 'Sunrise Residence',
  int rooms = 2,
  List<String> photos = const [],
}) =>
    Property(
      id: 'listing-1',
      title: title,
      address: '4 Lamp Street',
      area: 'Downtown',
      university: 'Cairo University',
      distanceKm: 0.8,
      monthlyRent: 6000,
      deposit: 6000,
      additionalCosts: '',
      type: PropertyType.apartment,
      gender: GenderPref.any,
      furnished: true,
      rooms: rooms,
      availableBeds: 2,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: 0,
      reviewCount: 0,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: const [],
      photos: photos,
      landlordId: 'landlord-1',
      landlordName: 'Hana Adel',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 1,
    );

class _FakeProperties implements PropertyRepository {
  _FakeProperties({this.live, this.pages = const []});

  /// The listing as it is stored now; null means it was already removed.
  final Property? live;

  /// Pages returned by [moderationPage] in order; after the last one, an empty page with no more.
  final List<PropertyPage> pages;
  final deleted = <String>[];
  final pageCursors = <Object?>[];

  @override
  Future<PropertyPage> moderationPage({Object? cursor, int limit = 20}) async {
    pageCursors.add(cursor);
    final index = pageCursors.length - 1;
    if (index < pages.length) return pages[index];
    return const PropertyPage(items: [], hasMore: false);
  }

  @override
  Future<Property?> getById(String id) async => live;

  /// A landlord's listings as they change.
  final landlordListings = StreamController<List<Property>>.broadcast();

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) =>
      landlordListings.stream;

  /// What [contactPhone] gives for each listing.
  final phones = <String, String>{};

  @override
  Future<String?> contactPhone(String propertyId) async =>
      phones[propertyId] ?? '';

  @override
  Future<void> delete(Property property) async => deleted.add(property.id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReviews implements ReviewRepository {
  _FakeReviews([this.stored = 0, this.live]);

  /// The review [find] answers with; null means there is none under the id.
  final Review? live;
  final deleted = <Review>[];

  @override
  Future<Review?> find(String reviewId) async =>
      live?.id == reviewId ? live : null;

  @override
  Future<bool> delete(Review review) async {
    deleted.add(review);
    return true;
  }

  /// How many reviews exist; [watchRecent] returns up to its limit of them.
  final int stored;
  final limits = <int>[];

  @override
  Stream<List<Review>> watchRecent({int limit = 100}) {
    limits.add(limit);
    return Stream.value([
      for (var i = 0; i < stored && i < limit; i++)
        Review(
          id: 'r$i',
          propertyId: 'listing-1',
          userId: 'u$i',
          userName: 'Student $i',
          rating: 4,
          categories: const ReviewCategories.uniform(4),
          comment: 'Comment $i',
          createdAt: stored - i,
        ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsers implements UserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) =>
      Stream.value(uid == 'landlord-1'
          ? const UserProfile(
              id: 'landlord-1',
              name: 'Hana Adel',
              email: 'hana@x.test',
              role: UserRole.landlord)
          : null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChat implements ChatRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotifications implements NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBookings implements BookingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One stored request, or none.
class _OneBooking implements BookingRepository {
  _OneBooking(this.booking);
  final Booking? booking;

  @override
  Stream<Booking?> watchById(String bookingId) =>
      Stream.value(booking?.id == bookingId ? booking : null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _requestReport = BookingReport(
  id: 'booking-1__landlord-1',
  bookingId: 'booking-1',
  propertyId: 'listing-1',
  propertyTitle: 'Sunrise Residence',
  studentId: 'student-1',
  landlordId: 'landlord-1',
  reporterId: 'landlord-1',
  text: 'Rude notes.',
  reason: 'Did not show up',
  status: 'open',
  createdAt: 10,
);

const _reportedBooking = Booking(
  id: 'booking-1',
  propertyId: 'listing-1',
  propertyTitle: 'Sunrise Residence',
  propertyPhoto: '',
  propertyRent: 3500,
  studentId: 'student-1',
  studentName: 'Sara',
  studentPhone: '',
  landlordId: 'landlord-1',
  kind: BookingKind.visit,
  date: '2026-11-20',
  timeSlot: '10:00 AM',
  roomOption: '',
  notes: 'Rude notes.',
  status: BookingStatus.accepted,
  createdAt: 1,
);

class _FakeDevices implements DeviceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePush implements PushGateway {
  @override
  Future<PushOutcome> enable(String uid) async => PushOutcome.registered;

  @override
  Future<bool> isPermissionBlocked() async => false;

  @override
  Future<void> disable(String uid) async {}

  @override
  Future<void> invalidate() async {}

  @override
  Stream<({String title, String body, PushTarget? target})> get foreground =>
      const Stream.empty();

  @override
  Stream<PushTarget> get opened => const Stream.empty();
}

UniStayServices _services({
  AuthRepository? auth,
  AdminRepository? admin,
  _FakeReports? reports,
  PropertyRepository? properties,
  _FakeReviews? reviews,
  VerificationRepository? verifications,
  BookingRepository? bookings,
}) =>
    UniStayServices(
      verifications: verifications,
      auth: auth ?? _FakeAuth(),
      users: _FakeUsers(),
      properties: properties ?? _FakeProperties(),
      reviews: reviews ?? _FakeReviews(),
      bookings: bookings ?? _FakeBookings(),
      chat: _FakeChat(),
      notifications: _FakeNotifications(),
      reports: reports ?? _FakeReports(),
      admin: admin ?? _FakeAdmin(),
      devices: _FakeDevices(),
      push: _FakePush(),
    );

class _FakeVerifications implements VerificationRepository {
  _FakeVerifications({this.files = const {}});

  /// The stored files by path; a path mapped to null cannot be read.
  final Map<String, Uint8List?> files;
  final read = <String>[];
  bool enforced = false;
  final _changes = StreamController<bool>.broadcast();

  void change(bool next) => _changes.add(enforced = next);

  @override
  Stream<bool> watchEnforced() async* {
    yield enforced;
    yield* _changes.stream;
  }

  @override
  Future<Uint8List?> documentBytes(String path) async {
    read.add(path);
    if (files.containsKey(path) && files[path] == null) {
      throw StateError('permission-denied');
    }
    return files[path];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

const _idPath = 'verification_docs/landlord-1/national-id-17-0.png';
const _leasePath = 'verification_docs/landlord-1/right-to-rent-17-1.png';
const _brokenPath = 'verification_docs/landlord-1/right-to-rent-17-2.png';

const _withFiles = Verification(
  userId: 'landlord-1',
  role: UserRole.landlord,
  status: VerificationStatus.pending,
  fullName: 'Hana Adel',
  // The last is another account's file: it is only named, never opened.
  documents: [
    _idPath,
    _leasePath,
    _brokenPath,
    'verification_docs/student-1/student-id-17-0.png'
  ],
  submittedAt: 1,
);

const _pending = Verification(
  userId: 'landlord-1',
  role: UserRole.landlord,
  status: VerificationStatus.pending,
  fullName: 'Hana Adel',
  documents: ['National ID', 'Lease contract'],
  submittedAt: 1,
);

const _student = AdminUser(
  profile: UserProfile(
      id: 'student-1',
      name: 'Omar Sami',
      email: 'omar@cu.edu.eg',
      role: UserRole.student),
);

const _landlord = AdminUser(
  profile: UserProfile(
      id: 'landlord-1',
      name: 'Hana Adel Abdelrahman',
      email: 'hana.abdelrahman@example.test',
      role: UserRole.landlord),
);

const _request = Booking(
  id: 'booking-1',
  propertyId: 'listing-1',
  propertyTitle: 'Sunrise Residence',
  propertyPhoto: '',
  propertyRent: 6000,
  studentId: 'student-1',
  studentName: 'Omar Sami',
  studentPhone: '',
  landlordId: 'landlord-1',
  kind: BookingKind.visit,
  date: '2026-12-02',
  timeSlot: '10:00 AM',
  roomOption: '',
  notes: '',
  status: BookingStatus.pending,
  createdAt: 1,
);

/// A dashboard with something on every page.
UniStayServices _full() {
  final admin = _FakeAdmin()
    ..accounts = const [_student, _landlord]
    ..records = const [
      _withFiles,
      Verification(
        userId: 'student-1',
        role: UserRole.student,
        status: VerificationStatus.pending,
        fullName: 'Omar Sami',
        documents: [],
        submittedAt: 2,
      ),
    ]
    ..requests = const [_request]
    ..stats = const AdminBreakdown(
        students: 9,
        landlords: 3,
        pendingVerifications: 2,
        openListingReports: 1,
        featuredListings: 1)
    ..activity = UserActivity(listings: [_listing()]);
  admin.entries.add(const AdminLogEntry(
      adminId: 'admin-1',
      action: AdminAction.listingFeatured,
      targetId: 'listing-1',
      summary: 'Sunrise',
      createdAt: 1));
  return _services(
    auth: _FakeAuth(uid: 'admin-1'),
    admin: admin,
    reports: _FakeReports(
        messages: [_messageReport(1, 'open')], reviews: [_reviewReport()]),
    properties: _FakeProperties(pages: [
      PropertyPage(items: [
        _listing(
            title: 'A rather long listing title near the university campus')
      ], hasMore: true),
    ]),
    reviews: _FakeReviews(2),
    verifications: _FakeVerifications(),
  );
}

/// Lets the page and its menu settle, without waiting for a spinner to stop.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The dashboard at [size], in the language and theme asked for.
Future<void> _openDashboard(WidgetTester tester, UniStayServices services,
    {required Size size,
    double textScale = 1,
    bool arabic = false,
    bool dark = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(AdminApp(key: UniqueKey(), services: services));
  await _frames(tester);
  final settings =
      tester.element(find.byType(Navigator).first).read<SettingsCubit>();
  if (arabic != settings.state.isArabic) settings.toggleLanguage();
  if (dark != settings.state.darkMode) settings.toggleDarkMode();
  await _frames(tester);
}

/// Goes to [section] through the sidebar, or through the drawer on a narrow window.
Future<void> _visit(WidgetTester tester, AdminSection section) async {
  var item = find.widgetWithIcon(ListTile, section.icon);
  if (tester.view.physicalSize.width < 720) {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await _frames(tester);
    item = find.descendant(of: find.byType(Drawer), matching: item);
  }
  await tester.ensureVisible(item.first);
  await _frames(tester);
  await tester.tap(item.first);
  await _frames(tester);
}

/// Whose totals cannot be read the first time.
class _FailingTotals extends _FakeAdmin {
  int reads = 0;

  @override
  Future<AdminOverviewStats> overviewStats() => ++reads == 1
      ? Future.error(StateError('unavailable'))
      : super.overviewStats();
}

/// Whose administrator list cannot be read the first time.
class _FailingAccessCheck extends _FakeAdmin {
  @override
  Future<bool> isAdmin(String uid) async {
    final answer = await super.isAdmin(uid);
    if (isAdminCalls == 1) throw StateError('unavailable');
    return answer;
  }
}

/// Whose administrator list answers when the test says.
class _SlowAccessCheck extends _FakeAdmin {
  final answer = Completer<bool>();

  @override
  Future<bool> isAdmin(String uid) => answer.future;
}

Future<void> _openSection(
    WidgetTester tester, UniStayServices services, String section) async {
  final initialSection = switch (section) {
    'Overview' => AdminSection.overview,
    'Verifications' => AdminSection.verifications,
    'Users' => AdminSection.users,
    'Listings' => AdminSection.listings,
    'Bookings' => AdminSection.bookings,
    'Reviews' => AdminSection.reviews,
    'Reports' => AdminSection.reports,
    'Support' => AdminSection.support,
    'Billing' => AdminSection.billing,
    'Activity log' => AdminSection.activity,
    _ => throw ArgumentError.value(section, 'section', 'Unknown admin section'),
  };
  await tester
      .pumpWidget(AdminApp(services: services, initialSection: initialSection));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('totals that cannot be read say so, and can be tried again',
      (tester) async {
    final admin = _FailingTotals();
    await tester.pumpWidget(AdminApp(
        services: _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
        initialSection: AdminSection.overview));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
    expect(find.text('0'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(ErrorState), findsNothing);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('the navigation marks unfinished sections as coming soon',
      (tester) async {
    await _openDashboard(tester, _full(), size: const Size(1200, 900));

    for (final section in AdminSection.values) {
      final item = find.widgetWithIcon(ListTile, section.icon);
      expect(item, findsOneWidget, reason: '${section.name} remains visible');
      final tile = tester.widget<ListTile>(item);
      if (AdminSection.available.contains(section)) {
        expect(tile.enabled, isTrue);
      } else {
        expect(tile.enabled, isFalse);
        expect(find.descendant(of: item, matching: find.text('Coming soon')),
            findsOneWidget);
      }
    }
  });

  group('accessibility', () {
    for (final arabic in [false, true]) {
      final language = arabic ? 'Arabic' : 'English';
      for (final textScale in [1.0, 2.0]) {
        for (final size in [
          const Size(360, 740),
          const Size(360, 5000),
          const Size(1200, 900)
        ]) {
          testWidgets(
              'no page overflows at ${size.width.round()}x${size.height.round()}, text x$textScale, in $language',
              (tester) async {
            final problems = <String>[];
            var where = 'start';
            final report = FlutterError.onError;
            FlutterError.onError = (details) {
              final text = details.toString();
              final place = RegExp(r'file:///\S+?/(lib|test)/\S+\.dart:\d+')
                  .firstMatch(text)
                  ?.group(0);
              problems.add(
                  '$where: ${details.exceptionAsString().split('\n').first} ${place ?? ''}');
            };
            try {
              await _openDashboard(tester, _full(),
                  size: size, textScale: textScale, arabic: arabic);
              for (final section in AdminSection.available) {
                where = section.name;
                await _visit(tester, section);
                if (section == AdminSection.users) {
                  where = 'user detail';
                  await tester.scrollUntilVisible(find.text('Omar Sami'), 200,
                      scrollable: find
                          .descendant(
                              of: find.byType(UsersScreen),
                              matching: find.byType(Scrollable))
                          .first);
                  await tester.ensureVisible(find.text('Omar Sami'));
                  await _frames(tester);
                  await tester.tap(find.text('Omar Sami'));
                  await _frames(tester);
                  tester
                      .state<NavigatorState>(find.byType(Navigator).first)
                      .pop();
                  await _frames(tester);
                }
              }
            } finally {
              FlutterError.onError = report;
            }
            expect(problems.toSet().join('\n'), isEmpty);
          });
        }
      }

      for (final dark in [false, true]) {
        for (final width in [360.0, 1200.0]) {
          testWidgets(
              'the pages meet the guidelines at ${width.round()}, ${dark ? 'dark' : 'light'}, in $language',
              (tester) async {
            final semantics = tester.ensureSemantics();
            await _openDashboard(tester, _full(),
                size: Size(width, 3000), arabic: arabic, dark: dark);
            final problems = <String>[];
            for (final section in AdminSection.available) {
              await _visit(tester, section);
              for (final guideline in [
                androidTapTargetGuideline,
                labeledTapTargetGuideline,
                textContrastGuideline
              ]) {
                final result = await guideline.evaluate(tester);
                if (!result.passed) {
                  problems.add('${section.name}: ${result.reason}');
                }
              }
            }
            expect(problems.join('\n'), isEmpty);
            semantics.dispose();
          });
        }
      }
    }
  });

  testWidgets('approving a pending verification records who decided',
      (tester) async {
    final admin = _FakeAdmin()..records = const [_pending];
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
        'Verifications');

    expect(find.text('Hana Adel'), findsOneWidget);
    expect(find.textContaining('Lease contract'), findsOneWidget);
    await tester.ensureVisible(find.text('Approve'));
    await tester.tap(find.text('Approve'));
    await tester.pump();

    expect(admin.decisions.single.status, VerificationStatus.approved);
    expect(admin.decisions.single.reviewedBy, 'admin-1');
    expect(admin.decisions.single.documents, ['National ID', 'Lease contract']);
    // A landlord's approval does not end.
    expect(admin.decisions.single.expiresAt, 0);
    await tester.pump(const Duration(seconds: 4));
  });

  group('approvals that end, and deleted documents', () {
    const day = Duration.millisecondsPerDay;
    final past = DateTime.utc(2025, 9, 30, 21).millisecondsSinceEpoch;
    final future = DateTime.utc(2096, 9, 30, 21).millisecondsSinceEpoch;
    Verification record(
      VerificationStatus status, {
      int expiresAt = 0,
      List<String> documents = const ['National ID'],
      String name = 'Omar Sami',
      String userId = 'student-1',
    }) {
      final now = DateTime.now().millisecondsSinceEpoch;
      return Verification(
        userId: userId,
        role: UserRole.student,
        status: status,
        fullName: name,
        documents: documents,
        submittedAt: now - 40 * day,
        reviewedAt: status == VerificationStatus.pending ? 0 : now - 39 * day,
        expiresAt: expiresAt,
      );
    }

    Future<void> filter(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }

    testWidgets(
        "approving a student sets the end the rule gives; asking again sets none",
        (tester) async {
      final admin = _FakeAdmin()
        ..records = [record(VerificationStatus.pending)];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');
      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pump();

      final approved = admin.decisions.single;
      expect(
          approved.expiresAt,
          Verification.approvalEnd(UserRole.student,
              DateTime.fromMillisecondsSinceEpoch(approved.reviewedAt)));
      expect(approved.expiresAt, greaterThan(approved.reviewedAt + 59 * day));
      await tester.pump(const Duration(seconds: 4));

      await tester.ensureVisible(find.text('Ask to resubmit'));
      await tester.tap(find.text('Ask to resubmit'));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      await tester.enterText(
          find.descendant(of: dialog, matching: find.byType(EditableText)),
          'Blurred');
      await tester.tap(find
          .descendant(of: dialog, matching: find.text('Ask to resubmit'))
          .last);
      await tester.pumpAndSettle();
      expect(admin.decisions.last.expiresAt, 0);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets(
        'the expired filter shows when it ended, and approving again gives a new end',
        (tester) async {
      final admin = _FakeAdmin()
        ..records = [
          record(VerificationStatus.expired, expiresAt: past),
          record(VerificationStatus.approved,
              expiresAt: future, name: 'Mona Adel', userId: 'student-2'),
        ];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');

      await filter(tester, 'Expired (1)');
      expect(find.text('Omar Sami'), findsOneWidget);
      expect(find.text('Mona Adel'), findsNothing);
      expect(find.textContaining('Approval ended'), findsOneWidget);
      // Only approving is open from here.
      expect(find.text('Reject'), findsNothing);
      expect(find.text('Revoke'), findsNothing);

      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pump();
      expect(admin.decisions.single.status, VerificationStatus.approved);
      expect(admin.decisions.single.expiresAt,
          greaterThan(DateTime.now().millisecondsSinceEpoch));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('an approval shows when it ends', (tester) async {
      final admin = _FakeAdmin()
        ..records = [record(VerificationStatus.approved, expiresAt: future)];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');

      await filter(tester, 'Approved (1)');
      expect(find.textContaining('Approval ends'), findsOneWidget);
      expect(find.textContaining('10/1/2096'), findsOneWidget);
    });

    testWidgets('a card with no documents left says they were deleted',
        (tester) async {
      final admin = _FakeAdmin()
        ..records = [record(VerificationStatus.approved, documents: const [])];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');

      await filter(tester, 'Approved (1)');
      expect(find.text('Documents were deleted 30 days after the decision.'),
          findsOneWidget);
      expect(find.text('No documents listed'), findsNothing);
    });

    testWidgets(
        'account details omit verification data not provided by the API',
        (tester) async {
      final admin = _FakeAdmin()
        ..accounts = [
          AdminUser(
            profile: _student.profile,
            verification: record(VerificationStatus.expired,
                expiresAt: past, documents: const []),
          ),
        ];
      await _openSection(tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Users');
      await tester.tap(find.text('Omar Sami'));
      await tester.pumpAndSettle();

      final detail = find.byType(Dialog);
      Finder inDetail(Finder f) => find.descendant(of: detail, matching: f);
      expect(inDetail(find.text('Expired')), findsNothing);
      expect(inDetail(find.textContaining('Approval ended')), findsNothing);
      expect(inDetail(find.textContaining('Documents were deleted')),
          findsNothing);
      expect(inDetail(find.text('omar@cu.edu.eg')), findsOneWidget);
    });
  });

  group('a phone number or document used by another account', () {
    const phone = 'Same phone as another account';
    const document = 'Same document as another account';
    const hana = AdminUser(
      profile: UserProfile(
          id: 'landlord-1',
          name: 'Hana Adel',
          email: 'hana@x.test',
          role: UserRole.landlord),
      verification: _pending,
    );
    const omar = AdminUser(
      profile: UserProfile(
          id: 'student-1',
          name: 'Omar Sami',
          email: 'omar@cu.edu.eg',
          role: UserRole.student),
    );

    _FakeAdmin shared(
            {List<String> samePhone = const [],
            List<String> sameDocument = const []}) =>
        _FakeAdmin()
          ..records = const [_pending]
          ..accounts = const [hana, omar]
          ..flags = {
            'landlord-1': VerificationFlags(
                userId: 'landlord-1',
                samePhone: samePhone,
                sameDocument: sameDocument),
          };

    UniStayServices as(_FakeAdmin admin) =>
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin);

    Future<void> open(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets(
        'is said on the queue card, opens those accounts, and blocks no decision',
        (tester) async {
      final admin = shared(
          samePhone: ['student-1'], sameDocument: ['student-1', 'deleted-7']);
      await _openSection(tester, as(admin), 'Verifications');
      expect(find.text(phone), findsOneWidget);
      expect(find.text(document), findsOneWidget);

      await open(tester, find.text(phone));
      final list = find.byType(Dialog);
      expect(find.descendant(of: list, matching: find.text('Omar Sami')),
          findsOneWidget);
      expect(
          find.descendant(
              of: list, matching: find.textContaining('blocks nothing')),
          findsOneWidget);
      expect(
          find.descendant(
              of: list, matching: find.text('This account has no profile')),
          findsNothing);
      await open(
          tester, find.descendant(of: list, matching: find.text('Omar Sami')));
      // The account's own page, over the list.
      expect(find.byType(Dialog), findsNWidgets(2));
      expect(
          find.descendant(
              of: find.byType(Dialog).last,
              matching: find.text('omar@cu.edu.eg')),
          findsWidgets);
      await open(tester, find.byTooltip('Close').last);
      await open(tester, find.byTooltip('Close'));
      expect(find.byType(Dialog), findsNothing);

      await open(tester, find.text(document));
      expect(find.text('This account has no profile'), findsOneWidget);
      expect(find.text('deleted-7'), findsOneWidget);
      expect(find.text('Omar Sami'), findsOneWidget);
      await open(tester, find.byTooltip('Close'));

      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pump();
      expect(admin.decisions.single.status, VerificationStatus.approved);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a list that is not all of the accounts says there are more',
        (tester) async {
      const more = 'More accounts share this than are listed here.';
      final admin =
          shared(samePhone: ['student-1'], sameDocument: ['student-1']);
      admin.flags = {
        'landlord-1': VerificationFlags.fromMap('landlord-1', const {
          'samePhone': ['student-1'],
          'samePhoneMore': true,
          'sameDocument': ['student-1'],
        }),
      };
      await _openSection(tester, as(admin), 'Verifications');
      await open(tester, find.text(phone));
      expect(find.text(more), findsOneWidget);
      await open(tester, find.byTooltip('Close'));
      await open(tester, find.text(document));
      expect(find.text(more), findsNothing);
    });

    testWidgets('only the kind that is shared is said', (tester) async {
      await _openSection(
          tester, as(shared(sameDocument: ['student-1'])), 'Verifications');
      expect(find.text(document), findsOneWidget);
      expect(find.text(phone), findsNothing);
    });

    testWidgets('an account sharing nothing carries no warning',
        (tester) async {
      await _openSection(tester, as(_FakeAdmin()..records = const [_pending]),
          'Verifications');
      expect(find.text('Hana Adel'), findsOneWidget);
      expect(find.text(phone), findsNothing);
      expect(find.text(document), findsNothing);
      expect(
          find.text('Could not check for a reused phone number or document.'),
          findsNothing);
    });

    testWidgets('warnings that cannot be read are said to be unchecked',
        (tester) async {
      final admin = shared(samePhone: ['student-1'])
        ..flagsFailure = StateError('permission-denied');
      await _openSection(tester, as(admin), 'Verifications');
      expect(
          find.text('Could not check for a reused phone number or document.'),
          findsOneWidget);
      expect(find.text(phone), findsNothing);
    });

    testWidgets('accounts that fail to load can be tried again',
        (tester) async {
      final admin = shared(samePhone: ['student-1'])..userFailures = 1;
      await _openSection(tester, as(admin), 'Verifications');
      await open(tester, find.text(phone));
      expect(find.text('Could not load accounts.'), findsOneWidget);
      await open(tester, find.text('Try again'));
      expect(find.text('Omar Sami'), findsOneWidget);
    });

    testWidgets(
        'account details omit identity warnings not provided by the API',
        (tester) async {
      final admin =
          shared(samePhone: ['student-1'], sameDocument: ['student-1']);
      await _openSection(tester, as(admin), 'Users');
      await open(tester, find.text('Hana Adel'));

      final detail = find.byType(Dialog);
      expect(find.descendant(of: detail, matching: find.text(phone)),
          findsNothing);
      expect(find.descendant(of: detail, matching: find.text(document)),
          findsNothing);
      expect(find.descendant(of: detail, matching: find.text('Hana Adel')),
          findsOneWidget);
      expect(
          find.descendant(of: detail, matching: find.text('Suspend account')),
          findsNWidgets(2));
    });

    testWidgets('is said in Arabic', (tester) async {
      await _openSection(
          tester,
          as(shared(samePhone: ['student-1'], sameDocument: ['student-1'])),
          'Verifications');
      await open(tester, find.text('العربية'));
      expect(find.text('رقم الهاتف نفسه في حساب آخر'), findsOneWidget);
      expect(find.text('المستند نفسه في حساب آخر'), findsOneWidget);
      expect(find.text(phone), findsNothing);
    });
  });

  testWidgets(
      'requiring verification is off, and each change is confirmed first',
      (tester) async {
    final verifications = _FakeVerifications();
    final admin = _FakeAdmin()..onEnforce = verifications.change;
    await _openSection(
        tester,
        _services(
            auth: _FakeAuth(uid: 'admin-1'),
            admin: admin,
            verifications: verifications),
        'Verifications');
    final toggle = find.widgetWithText(SwitchListTile, 'Require verification');
    bool on() => tester.widget<SwitchListTile>(toggle).value;
    Future<void> answer(String label) async {
      await tester.tap(
          find.descendant(of: find.byType(Dialog), matching: find.text(label)));
      await tester.pumpAndSettle();
    }

    expect(on(), isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Require verification?'), findsOneWidget);
    await answer('Cancel');
    expect(admin.enforcements, isEmpty);
    expect(on(), isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await answer('Require it');
    expect(admin.enforcements, [(true, 'admin-1')]);
    expect(on(), isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Stop requiring verification?'), findsOneWidget);
    await answer('Stop requiring it');
    expect(admin.enforcements.last, (false, 'admin-1'));
    expect(on(), isFalse);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('each document opens in a dialog, downloaded only when asked for',
      (tester) async {
    final verifications =
        _FakeVerifications(files: {_idPath: _png, _brokenPath: null});
    final admin = _FakeAdmin()..records = const [_withFiles];
    await _openSection(
        tester,
        _services(
            auth: _FakeAuth(uid: 'admin-1'),
            admin: admin,
            verifications: verifications),
        'Verifications');

    expect(find.textContaining('verification_docs/student-1/'), findsOneWidget);
    expect(find.textContaining('Open Student ID'), findsNothing);
    expect(verifications.read, isEmpty);

    Future<void> open(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    Future<void> close() async {
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }

    await open('Open National ID 1');
    expect(
        find.descendant(of: find.byType(Dialog), matching: find.byType(Image)),
        findsOneWidget);
    await close();
    await open('Open Proof of right to rent 2');
    expect(find.text('This file does not exist.'), findsOneWidget);
    await close();
    await open('Open Proof of right to rent 3');
    expect(find.text('Could not open this document.'), findsOneWidget);
    await close();

    expect(verifications.read, [_idPath, _leasePath, _brokenPath]);
  });

  testWidgets('rejecting a verification needs a written reason',
      (tester) async {
    final admin = _FakeAdmin()..records = const [_pending];
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
        'Verifications');

    await tester.ensureVisible(find.text('Reject'));
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    await tester
        .tap(find.descendant(of: dialog, matching: find.text('Reject')).last);
    await tester.pump();
    expect(find.text('Write a reason first.'), findsOneWidget);
    expect(admin.decisions, isEmpty);

    await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(EditableText)),
        'The ID is unreadable');
    await tester
        .tap(find.descendant(of: dialog, matching: find.text('Reject')).last);
    await tester.pumpAndSettle();
    expect(admin.decisions.single.status, VerificationStatus.rejected);
    expect(admin.decisions.single.note, 'The ID is unreadable');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('users can be searched, and suspending one asks why',
      (tester) async {
    final admin = _FakeAdmin()..accounts = const [_student];
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Users');

    await tester.enterText(find.byType(EditableText).first, 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No accounts match.'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, 'omar');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Omar Sami'));
    await tester.pumpAndSettle();
    final detail = find.byType(Dialog);
    final suspend = find.descendant(
        of: detail, matching: find.widgetWithText(InkWell, 'Suspend account'));
    await tester.scrollUntilVisible(suspend, 200,
        scrollable: find
            .descendant(of: detail, matching: find.byType(Scrollable))
            .first);
    await tester.tap(suspend);
    await tester.pumpAndSettle();

    final reason = find.byType(Dialog).last;
    await tester.enterText(
        find.descendant(of: reason, matching: find.byType(EditableText)),
        'Fake listings');
    await tester.tap(
        find.descendant(of: reason, matching: find.text('Suspend account')));
    await tester.pumpAndSettle();

    expect(admin.suspensions, {'student-1': 'Fake listings'});
    expect(find.text('Restore account'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('user moderation does not load Firebase Storage avatars',
      (tester) async {
    final admin = _FakeAdmin()
      ..accounts = const [
        AdminUser(
          profile: UserProfile(
            id: 'student-1',
            name: 'Omar Sami',
            email: 'omar@cu.edu.eg',
            role: UserRole.student,
            avatarUrl: 'https://firebasestorage.googleapis.com/avatar.png',
          ),
        ),
      ];
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Users');

    expect(find.byType(Image), findsNothing);
    await tester.tap(find.text('Omar Sami'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
  });

  testWidgets(
      'only the landlords of the requests shown are asked for their names, once',
      (tester) async {
    final admin = _FakeAdmin()..requests = const [_request];
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Bookings');

    expect(admin.namesAsked, [
      {_request.landlordId},
    ]);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    // The accounts are not all read for it.
    expect(admin.namesAsked, hasLength(1));
  });

  testWidgets('deleting a request confirms first', (tester) async {
    final admin = _FakeAdmin()..requests = const [_request];
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Bookings');

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(admin.deletedBookings, isEmpty);
    await tester.tap(find.descendant(
        of: find.byType(Dialog), matching: find.text('Delete')));
    await tester.pumpAndSettle();

    expect(admin.deletedBookings, ['booking-1']);
    expect(find.text('Sunrise Residence'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('featuring a listing is written to the activity log',
      (tester) async {
    final admin = _FakeAdmin();
    final properties = _FakeProperties(pages: [
      PropertyPage(items: [_listing()], hasMore: false),
    ]);
    await _openSection(
        tester,
        _services(
            auth: _FakeAuth(uid: 'admin-1'),
            admin: admin,
            properties: properties),
        'Listings');

    await tester.enterText(
        find.byType(EditableText).first, 'nothing like this');
    await tester.pumpAndSettle();
    expect(find.text('Sunrise Residence'), findsNothing);
    expect(
        find.text('No listing matches in the loaded pages.'), findsOneWidget);
  });

  group('inspection mark', () {
    const mark =
        Inspection(date: '2026-11-20', note: 'Checked the rooms.', at: 1);

    Future<(_FakeAdmin, _FakeProperties)> openListings(WidgetTester tester,
        {Inspection? stored, Property? live}) async {
      final admin = _FakeAdmin();
      final properties = _FakeProperties(live: live, pages: [
        PropertyPage(
            items: [_listing().copyWith(inspection: () => stored)],
            hasMore: false),
      ]);
      await _openSection(
          tester,
          _services(
              auth: _FakeAuth(uid: 'admin-1'),
              admin: admin,
              properties: properties),
          'Listings');
      return (admin, properties);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder inDialog(String text) =>
        find.descendant(of: find.byType(Dialog), matching: find.text(text));

    testWidgets(
        'marking asks for a note, saves today with it, and shows the badge',
        (tester) async {
      final (admin, _) = await openListings(tester);
      expect(find.byType(InspectedBadge), findsNothing);

      await tap(tester, find.text('Mark inspected'));
      expect(find.textContaining('Every user can see the date and the note'),
          findsOneWidget);
      // A note of spaces is no note.
      await tester.enterText(
          find.descendant(
              of: find.byType(Dialog), matching: find.byType(EditableText)),
          '   ');
      await tap(tester, inDialog('Mark inspected'));
      expect(find.text('Write a short note first.'), findsOneWidget);
      expect(admin.inspections, isEmpty);

      final today = Inspection.latestDay(DateTime.now());
      await tester.enterText(
          find.descendant(
              of: find.byType(Dialog), matching: find.byType(EditableText)),
          '  Matches the photos. ');
      await tap(tester, inDialog('Mark inspected'));

      final (id, saved, by) = admin.inspections.single;
      expect((id, by), ('listing-1', 'admin-1'));
      expect(saved!.note, 'Matches the photos.');
      expect(saved.date, isoDate(today));
      expect(saved.at, greaterThan(0));
      expect(find.text('Inspected ${formatDate(today.millisecondsSinceEpoch)}'),
          findsOneWidget);
      expect(find.text('Remove inspection'), findsOneWidget);
      expect(find.text('Mark inspected'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('cancelling the dialog saves nothing', (tester) async {
      final (admin, _) = await openListings(tester);

      await tap(tester, find.text('Mark inspected'));
      await tap(tester, inDialog('Cancel'));

      expect(admin.inspections, isEmpty);
      expect(find.byType(InspectedBadge), findsNothing);
    });

    testWidgets(
        'the details show the note, and removing the mark confirms first',
        (tester) async {
      final (admin, _) = await openListings(tester, stored: mark);
      expect(find.text('Inspected 11/20/2026'), findsOneWidget);
      await tap(tester, find.text('Details'));
      expect(find.text('Inspection note: Checked the rooms.'), findsOneWidget);

      await tap(tester, find.text('Remove inspection'));
      await tap(tester, inDialog('Cancel'));
      expect(admin.inspections, isEmpty);
      await tap(tester, find.text('Remove inspection'));
      await tap(tester, inDialog('Remove inspection'));

      expect(admin.inspections.single, ('listing-1', null, 'admin-1'));
      expect(find.byType(InspectedBadge), findsNothing);
      expect(find.textContaining('Inspection note'), findsNothing);
      expect(find.text('Mark inspected'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets(
        'a listing changed since it was loaded is not marked, and is shown as it is now',
        (tester) async {
      final (admin, _) =
          await openListings(tester, live: _listing(title: 'Another Flat'));
      admin.inspectionFailure =
          const AppFailure('changed', code: FailureCodes.listingChanged);

      await tap(tester, find.text('Mark inspected'));
      await tester.enterText(
          find.descendant(
              of: find.byType(Dialog), matching: find.byType(EditableText)),
          'Seen.');
      await tap(tester, inDialog('Mark inspected'));

      expect(find.textContaining('This listing changed since it was loaded'),
          findsOneWidget);
      expect(find.text('Another Flat'), findsOneWidget);
      expect(find.text('Sunrise Residence'), findsNothing);
      expect(find.byType(InspectedBadge), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a failed save leaves the listing unmarked', (tester) async {
      final (admin, _) = await openListings(tester);
      admin.inspectionFailure = StateError('offline');

      await tap(tester, find.text('Mark inspected'));
      await tester.enterText(
          find.descendant(
              of: find.byType(Dialog), matching: find.byType(EditableText)),
          'Seen.');
      await tap(tester, inDialog('Mark inspected'));

      expect(find.text('Could not update the listing. Please try again.'),
          findsOneWidget);
      expect(find.byType(InspectedBadge), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('the activity log names both actions', (tester) async {
      final admin = _FakeAdmin()
        ..entries.addAll(const [
          AdminLogEntry(
              adminId: 'admin-1',
              action: AdminAction.listingInspected,
              targetId: 'listing-1',
              createdAt: 2),
          AdminLogEntry(
              adminId: 'admin-1',
              action: AdminAction.listingInspectionRemoved,
              targetId: 'listing-2',
              createdAt: 1),
        ]);
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Activity log');

      expect(find.text('Marked listing inspected'), findsOneWidget);
      expect(find.text('Removed inspection mark'), findsOneWidget);
    });
  });

  group('a listing hidden from students', () {
    const landlord = AdminUser(
      profile: UserProfile(
          id: 'landlord-1',
          name: 'Hana Adel',
          email: 'hana@x.test',
          role: UserRole.landlord),
    );

    testWidgets('is marked in the listings, and a shown one is not',
        (tester) async {
      final properties = _FakeProperties(pages: [
        PropertyPage(
            items: [_listing().copyWith(hidden: true), _listing()],
            hasMore: false),
      ]);
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
          'Listings');

      expect(find.text('Sunrise Residence'), findsNWidgets(2));
      expect(find.text('Hidden from students'), findsOneWidget);
    });

    testWidgets('account details omit listing activity not provided by the API',
        (tester) async {
      final admin = _FakeAdmin()
        ..accounts = const [landlord]
        ..activity = UserActivity(
            listings: [_listing().copyWith(hidden: true), _listing()]);
      await _openSection(tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Users');
      await tester.tap(find.text('Hana Adel'));
      await tester.pumpAndSettle();

      expect(find.text('Sunrise Residence'), findsNothing);
      expect(find.text('Hidden from students'), findsNothing);
      expect(find.text('Suspend account'), findsNWidgets(2));
    });
  });

  testWidgets("a listing's details show the phone stored apart from it",
      (tester) async {
    final properties = _FakeProperties(pages: [
      PropertyPage(items: [_listing()], hasMore: false),
    ])
      ..phones['listing-1'] = '0100000001';
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
        'Listings');

    expect(find.text('0100000001'), findsNothing);
    await tester.ensureVisible(find.text('Details'));
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(find.text('0100000001'), findsOneWidget);
  });

  testWidgets('listing moderation does not load Firebase Storage photos',
      (tester) async {
    final properties = _FakeProperties(pages: [
      PropertyPage(items: [
        _listing(photos: const [
          'https://firebasestorage.googleapis.com/listing.jpg'
        ])
      ], hasMore: false),
    ]);
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
        'Listings');

    await tester.ensureVisible(find.text('Details'));
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(find.text('Photo review is not available through the API yet.'),
        findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('the overview shows API stats without linking to hidden sections',
      (tester) async {
    final admin = _FakeAdmin()
      ..overview = const AdminOverviewStats(
        students: 9,
        landlords: 3,
        admins: 1,
        suspended: 2,
        listings: 7,
        hiddenListings: 1,
        pausedListings: 2,
        featuredListings: 1,
        bookingsByStatus: {BookingStatus.pending: 4},
        openReports: 3,
        openTickets: 5,
        answeredTickets: 2,
      )
      ..records = const [_pending];
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Overview');

    expect(find.text('13'), findsOneWidget);
    expect(find.text('Open reports'), findsOneWidget);
    expect(find.text('Open support tickets'), findsOneWidget);
    expect(find.text('Administrators'), findsOneWidget);
    expect(find.text('Hidden listings'), findsOneWidget);

    await tester.tap(find.text('Open reports'));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewScreen), findsOneWidget);
    expect(find.text('Hana Adel'), findsNothing);
  });

  testWidgets('the narrow drawer marks unfinished sections as coming soon',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        AdminApp(services: _services(auth: _FakeAuth(uid: 'admin-1'))));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final section in AdminSection.values) {
      final item = find.widgetWithIcon(ListTile, section.icon);
      expect(item, findsOneWidget, reason: '${section.name} remains visible');
      final tile = tester.widget<ListTile>(item);
      if (AdminSection.available.contains(section)) {
        expect(tile.enabled, isTrue);
      } else {
        expect(tile.enabled, isFalse);
        expect(find.descendant(of: item, matching: find.text('Coming soon')),
            findsOneWidget);
      }
    }
    await tester.tap(find.widgetWithText(ListTile, 'Listings'));
    await tester.pumpAndSettle();

    expect(find.text('Listings'), findsOneWidget);
  });

  testWidgets('the admin login renders in Arabic with no stray English words',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: LoginScreen(services: _services(auth: _FakeAuth())),
    ));
    await tester.pump();

    // The only English on the login screen: the brand name ("UniStay Admin") and the language
    // toggle, which names the other language in its own script.
    const allowed = {'UniStay', 'Admin', 'English'};
    final latinWord = RegExp(r'[A-Za-z]{2,}');
    final stray = <String>[];
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      final s = text.data ?? text.textSpan?.toPlainText() ?? '';
      for (final m in latinWord.allMatches(s)) {
        if (!allowed.contains(m.group(0))) stray.add(s);
      }
    }
    expect(stray, isEmpty);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });

  testWidgets(
      'the login has a language toggle at the top end that keeps the form and rewords the error',
      (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    final auth = _FakeAuth();
    await tester.pumpWidget(AdminApp(services: _services(auth: auth)));
    await tester.pumpAndSettle();
    final toggle = find.text('العربية');
    expect(tester.getCenter(toggle).dx, greaterThan(180));
    expect(tester.getCenter(toggle).dy, lessThan(60));

    await tester.enterText(find.byType(EditableText).at(0), 'not-an-email');
    await tester.enterText(find.byType(EditableText).at(1), 'secret123');
    await tester.tap(find.text(en.adminSignIn));
    await tester.pump();
    expect(find.text(en.adminEnterValidEmail), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text(ar.adminEnterValidEmail), findsOneWidget);
    expect(find.text(en.adminEnterValidEmail), findsNothing);
    expect(tester.getCenter(find.text('English')).dx, lessThan(180));
    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map((f) => f.controller.text);
    expect(fields, ['not-an-email', 'secret123']);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text(en.adminEnterValidEmail), findsOneWidget);
    expect(auth.signInCalls, 0);
  });

  testWidgets('signed-out user sees the admin login', (tester) async {
    await tester.pumpWidget(AdminApp(services: _services(auth: _FakeAuth())));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);
  });

  testWidgets('login rejects a malformed email without calling Firebase',
      (tester) async {
    final auth = _FakeAuth();
    await tester.pumpWidget(AdminApp(services: _services(auth: auth)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText).at(0), 'not-an-email');
    await tester.enterText(find.byType(EditableText).at(1), 'secret123');
    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.signInCalls, 0);
  });

  testWidgets('an access check that failed can be tried again', (tester) async {
    final admin = _FailingAccessCheck();
    await tester.pumpWidget(AdminApp(
        services: _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin)));
    await tester.pumpAndSettle();
    expect(find.text('Users'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(admin.isAdminCalls, 2);
    expect(find.widgetWithText(AppBar, 'Overview'), findsOneWidget);
  });

  testWidgets('a signed-in non-admin is refused', (tester) async {
    await tester.pumpWidget(AdminApp(
      services: _services(
          auth: _FakeAuth(uid: 'student-1'), admin: _FakeAdmin(admin: false)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('This account is not an administrator.'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);
  });

  testWidgets('an admin lands on the available Overview section',
      (tester) async {
    await tester.pumpWidget(
        AdminApp(services: _services(auth: _FakeAuth(uid: 'admin-1'))));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewScreen), findsOneWidget);
    expect(find.text('Platform totals'), findsOneWidget);
  });

  testWidgets('resolving a report calls the repository', (tester) async {
    final reports = _FakeReports();
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), reports: reports),
        'Reports');
    expect(find.text('Misleading photos'), findsOneWidget);

    await tester.tap(find.text('Resolve'));
    await tester.pump();
    expect(reports.resolved, ['listing-1__student-1']);

    // Let the success toast finish its timer so the test does not leave one pending.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'remove listing confirms the live listing details before deleting',
      (tester) async {
    final reports = _FakeReports();
    final properties = _FakeProperties(live: _listing());
    await _openSection(
        tester,
        _services(
            auth: _FakeAuth(uid: 'admin-1'),
            reports: reports,
            properties: properties),
        'Reports');
    await tester.tap(find.text('Remove listing'));
    await tester.pumpAndSettle();

    final dialog = find.byType(Dialog);
    expect(dialog, findsOneWidget);
    expect(
        find.descendant(
            of: dialog, matching: find.textContaining('4 Lamp Street')),
        findsOneWidget);
    expect(
        find.descendant(of: dialog, matching: find.textContaining('Hana Adel')),
        findsOneWidget);
    expect(properties.deleted, isEmpty);

    await tester.tap(
        find.descendant(of: dialog, matching: find.text('Remove listing')));
    await tester.pumpAndSettle();
    expect(properties.deleted, ['listing-1']);
    expect(reports.resolved, ['listing-1__student-1']);

    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'remove listing on an already deleted listing only resolves the report',
      (tester) async {
    final reports = _FakeReports();
    final properties = _FakeProperties();
    await _openSection(
        tester,
        _services(
            auth: _FakeAuth(uid: 'admin-1'),
            reports: reports,
            properties: properties),
        'Reports');
    await tester.tap(find.text('Remove listing'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(properties.deleted, isEmpty);
    expect(reports.resolved, ['listing-1__student-1']);
    expect(find.text('This listing was already removed. Report resolved.'),
        findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
  });

  group('review reports', () {
    Future<(_FakeAdmin, _FakeReports, _FakeReviews)> openReports(
        WidgetTester tester,
        {Review? live = _review,
        ReviewReport? filed}) async {
      final admin = _FakeAdmin()..accounts = const [_student, _landlord];
      final reports = _FakeReports(reviews: [filed ?? _reviewReport()]);
      final reviews = _FakeReviews(0, live);
      await _openSection(
          tester,
          _services(
              auth: _FakeAuth(uid: 'admin-1'),
              admin: admin,
              reports: reports,
              reviews: reviews,
              properties: _FakeProperties(live: _listing())),
          'Reports');
      await tester.tap(find.text('Review reports'));
      await tester.pumpAndSettle();
      return (admin, reports, reviews);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder inDialog(String text) =>
        find.descendant(of: find.byType(Dialog), matching: find.text(text));

    testWidgets(
        'shows the review text, the listing, the reporter and the reason',
        (tester) async {
      await openReports(tester);

      expect(find.text('"Awful people."'), findsOneWidget);
      expect(find.text('Sunrise Residence'), findsOneWidget);
      expect(find.text('Reported by Hana Adel Abdelrahman'), findsOneWidget);
      expect(find.textContaining('Reason: Abusive or offensive review'),
          findsOneWidget);
      expect(find.text('Delete review'), findsOneWidget);
      expect(find.text('Dismiss'), findsOneWidget);
    });

    testWidgets(
        'Delete review confirms first, then deletes it, resolves the report and logs it',
        (tester) async {
      final (admin, reports, reviews) = await openReports(tester);

      await tap(tester, find.text('Delete review'));
      await tap(tester, inDialog('Cancel'));
      expect(reviews.deleted, isEmpty);
      expect(reports.resolvedReviews, isEmpty);

      await tap(tester, find.text('Delete review'));
      await tap(tester, inDialog('Delete review'));

      expect(reviews.deleted.single, same(_review));
      expect(reports.resolvedReviews, [_reviewReport().id]);
      final entry = admin.entries.single;
      expect((entry.action, entry.targetId, entry.summary),
          (AdminAction.reviewDeleted, _review.id, 'Sunrise Residence'));
      expect(find.text('Review deleted and report resolved.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Dismiss keeps the review, resolves the report and logs it',
        (tester) async {
      final (admin, reports, reviews) = await openReports(tester);

      await tap(tester, find.text('Dismiss'));

      expect(reviews.deleted, isEmpty);
      expect(reports.resolvedReviews, [_reviewReport().id]);
      final entry = admin.entries.single;
      expect((entry.action, entry.targetId),
          (AdminAction.reviewReportDismissed, _review.id));
      await tester.pump(const Duration(seconds: 4));
    });

    for (final (name, live, filed) in <(String, Review?, ReviewReport?)>[
      ('already removed', null, null),
      (
        'replaced by a newer one',
        _review,
        _reviewReport(text: 'An earlier comment.')
      ),
    ]) {
      testWidgets('a review $name only has its report resolved',
          (tester) async {
        final (admin, reports, reviews) =
            await openReports(tester, live: live, filed: filed);

        await tap(tester, find.text('Delete review'));

        expect(find.byType(Dialog), findsNothing);
        expect(reviews.deleted, isEmpty);
        expect(reports.resolvedReviews, [_reviewReport().id]);
        expect(admin.entries, isEmpty);
        expect(
            find.text(
                'This review was already removed or replaced. Report resolved.'),
            findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
      });
    }

    testWidgets('a resolved report offers no action', (tester) async {
      await openReports(tester, filed: _reviewReport(status: 'resolved'));
      expect(find.text('No review reports.'), findsOneWidget);

      await tap(tester, find.widgetWithText(ChoicePill, 'Resolved'));

      expect(find.text('"Awful people."'), findsOneWidget);
      expect(find.text('Delete review'), findsNothing);
      expect(find.text('Dismiss'), findsNothing);
    });
  });

  group('reports beyond a page', () {
    // Far more newer reports than the 200 the app once read.
    const newer = 205;

    // Each kind: its tab, one open report behind the newer resolved ones, the text that shows it,
    // and the names of its two queries.
    final kinds = <(String, _FakeReports Function(), String, String, String)>[
      (
        'Listing reports',
        () => _FakeReports(listings: [
              _listingReport(0, 'open'),
              for (var i = 1; i <= newer; i++) _listingReport(i, 'resolved'),
            ]),
        'Listing 0',
        'open',
        'resolved',
      ),
      (
        'Message reports',
        () => _FakeReports(messages: [
              _messageReport(0, 'open'),
              for (var i = 1; i <= newer; i++)
                _messageReport(i, i.isEven ? 'resolved' : 'dismissed'),
            ]),
        '"Message 0"',
        'openMessages',
        'closedMessages',
      ),
      (
        'Review reports',
        () => _FakeReports(reviews: [
              _reviewReport(id: 'old', createdAt: 0, text: 'Comment 0'),
              for (var i = 1; i <= newer; i++)
                _reviewReport(
                    id: 'new-$i',
                    createdAt: i,
                    status: 'resolved',
                    text: 'Comment $i'),
            ]),
        '"Comment 0"',
        'openReviews',
        'resolvedReviews',
      ),
    ];

    for (final (kind, build, oldest, open, resolved) in kinds) {
      testWidgets(
          '$kind: an open one older than $newer resolved ones is shown, and the resolved are capped',
          (tester) async {
        final reports = build();
        await _openSection(
            tester,
            _services(auth: _FakeAuth(uid: 'admin-1'), reports: reports),
            'Reports');
        await tester.tap(find.text(kind));
        await tester.pumpAndSettle();

        expect(find.text(oldest), findsOneWidget);
        expect(find.text('Load more'), findsNothing);
        expect(reports.queries.last, (open, PageSizes.reports));

        await tester.tap(find.widgetWithText(ChoicePill, 'Resolved'));
        await tester.pumpAndSettle();

        expect(find.text(oldest), findsNothing);
        expect(reports.queries.last, (resolved, PageSizes.resolvedReports));
        final list = find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first;
        // The 100 newest of the resolved ones, and no further page.
        final last =
            oldest.replaceAll('0', '${newer - PageSizes.resolvedReports + 1}');
        await tester.scrollUntilVisible(find.text(last), 600,
            scrollable: list, maxScrolls: 200);
        expect(find.text('Load more'), findsNothing);
      });
    }

    testWidgets('Load more reaches every open report', (tester) async {
      const count = PageSizes.reports * 2 + 5;
      final reports = _FakeReports(listings: [
        for (var i = 0; i < count; i++) _listingReport(i, 'open')
      ]);
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), reports: reports),
          'Reports');
      final list = find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;

      for (var page = 1; page <= 2; page++) {
        await tester.scrollUntilVisible(find.text('Load more'), 600,
            scrollable: list, maxScrolls: 200);
        // Built just off screen is not yet in reach.
        await tester.ensureVisible(find.text('Load more'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Load more'));
        await tester.pumpAndSettle();
      }
      await tester.scrollUntilVisible(find.text('Listing 0'), 600,
          scrollable: list, maxScrolls: 200);

      expect(find.text('Load more'), findsNothing);
      expect(reports.queries, [
        ('open', PageSizes.reports),
        ('open', PageSizes.reports * 2),
        ('open', PageSizes.reports * 3),
      ]);
    });
  });

  group('every verification record can be reached', () {
    Verification record(int i, VerificationStatus status) => Verification(
          userId: 'user-${status.value}-$i',
          role: UserRole.student,
          status: status,
          fullName: '${status.value} person $i',
          documents: const [],
          submittedAt: i + 1,
          reviewedAt: status == VerificationStatus.pending ? 0 : i + 2,
        );

    testWidgets('each status is read a page at a time, with exact counts',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 40000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final admin = _FakeAdmin()
        ..records = [
          for (var i = 0; i < 120; i++) record(i, VerificationStatus.pending),
          for (var i = 0; i < 70; i++) record(i, VerificationStatus.rejected),
          record(0, VerificationStatus.expired),
        ];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');

      // Counted by the server, not from the page that is loaded.
      expect(find.text('Pending review (120)'), findsOneWidget);
      expect(find.text('Rejected (70)'), findsOneWidget);
      expect(find.text('Expired (1)'), findsOneWidget);
      expect(find.text('Approved (0)'), findsOneWidget);
      // The queue: oldest first, one page.
      expect(find.text('pending person 0'), findsOneWidget);
      expect(find.text('pending person 49'), findsOneWidget);
      expect(find.text('pending person 50'), findsNothing);

      for (var page = 2; page <= 3; page++) {
        await tester.ensureVisible(find.text('Load more'));
        await tester.tap(find.text('Load more'));
        await tester.pumpAndSettle();
      }
      expect(find.text('pending person 119'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);
      expect(admin.verificationQueries,
          contains((VerificationStatus.pending, 150)));

      // Another status starts from its first page, newest first, and reaches all of it.
      await tester.ensureVisible(find.text('Rejected (70)'));
      await tester.tap(find.text('Rejected (70)'));
      await tester.pumpAndSettle();
      expect(find.text('rejected person 69'), findsOneWidget);
      expect(find.text('rejected person 19'), findsNothing);
      await tester.ensureVisible(find.text('Load more'));
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(find.text('rejected person 0'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);

      // All statuses together are paged too.
      await tester.ensureVisible(find.text('All'));
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(admin.verificationQueries, contains((null, 50)));
      expect(find.text('Load more'), findsOneWidget);
    });

    testWidgets(
        'the counts follow a submission that arrives under another filter',
        (tester) async {
      final admin = _FakeAdmin()
        ..records = [record(0, VerificationStatus.rejected)];
      await _openSection(
          tester,
          _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          'Verifications');
      await tester.tap(find.text('Rejected (1)'));
      await tester.pumpAndSettle();

      admin.setRecords(
          [...admin.records, record(5, VerificationStatus.pending)]);
      await tester.pumpAndSettle();

      expect(find.text('Pending review (1)'), findsOneWidget);
      expect(find.text('pending person 5'), findsNothing);
    });
  });

  testWidgets('account details omit listing activity not provided by the API',
      (tester) async {
    const landlord = AdminUser(
      profile: UserProfile(
          id: 'landlord-1',
          name: 'Hana Adel',
          email: 'hana@x.test',
          role: UserRole.landlord),
    );
    final admin = _FakeAdmin()
      ..accounts = const [landlord]
      ..activity = UserActivity(listings: [_listing()]);
    await _openSection(tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin), 'Users');
    await tester.tap(find.text('Hana Adel'));
    await tester.pumpAndSettle();
    expect(find.text('Sunrise Residence'), findsNothing);
    expect(find.text('Hidden from students'), findsNothing);
    expect(find.text('Suspend account'), findsNWidgets(2));
  });

  testWidgets(
      'the admin verification email waits 60 seconds before it can be sent again',
      (tester) async {
    final auth = _FakeAuth(uid: 'admin-1', verified: false);
    await tester.pumpWidget(AdminApp(services: _services(auth: auth)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send verification email'));
    await tester.pump();
    expect(find.text('Resend in 60 s'), findsOneWidget);
    await tester.tap(find.text('Resend in 60 s'));
    await tester.pump();

    expect(auth.verificationEmailsSent, 1);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'an unverified admin account sees the verification gate and is not checked against the admin list',
      (tester) async {
    final auth = _FakeAuth(uid: 'admin-1', verified: false);
    final admin = _FakeAdmin();
    await tester
        .pumpWidget(AdminApp(services: _services(auth: auth, admin: admin)));
    await tester.pumpAndSettle();

    expect(find.text('Verify your email to use the admin dashboard.'),
        findsOneWidget);
    expect(admin.isAdminCalls, 0);
    expect(find.text('Overview'), findsNothing);

    await tester.tap(find.text('Send verification email'));
    await tester.pump();
    expect(auth.verificationEmailsSent, 1);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'after the link is clicked, I have verified opens the dashboard for an admin',
      (tester) async {
    final auth = _FakeAuth(uid: 'admin-1', verified: false);
    final admin = _FakeAdmin();
    await tester
        .pumpWidget(AdminApp(services: _services(auth: auth, admin: admin)));
    await tester.pumpAndSettle();

    auth.verified = true;
    await tester.tap(find.text('I have verified'));
    await tester.pumpAndSettle();

    expect(admin.isAdminCalls, 1);
    expect(find.byType(OverviewScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'an empty first page that has more still offers Load more, which fetches the next page',
      (tester) async {
    final properties = _FakeProperties(pages: [
      const PropertyPage(items: [], hasMore: true, cursor: 'page-2'),
      PropertyPage(items: [_listing()], hasMore: false),
    ]);
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
        'Listings');
    expect(find.text('No listings yet.'), findsNothing);
    expect(find.text('Sunrise Residence'), findsNothing);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(properties.pageCursors, [null, 'page-2']);
    expect(find.text('Sunrise Residence'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets(
      'a listing the student search would hide is still listed for moderation',
      (tester) async {
    final hidden = _listing(title: 'No Rooms Flat', rooms: 0);
    expect(queryProperties([hidden], search: '', filters: FilterState.defaults),
        isEmpty);
    final properties = _FakeProperties(pages: [
      PropertyPage(items: [hidden], hasMore: false),
    ]);
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
        'Listings');

    expect(find.text('No Rooms Flat'), findsOneWidget);
    expect(properties.pageCursors, [null]);
  });

  testWidgets('older reviews can be loaded beyond the newest 100',
      (tester) async {
    final reviews = _FakeReviews(130);
    await _openSection(
        tester,
        _services(auth: _FakeAuth(uid: 'admin-1'), reviews: reviews),
        'Reviews');
    expect(find.text('Comment 0'), findsOneWidget);
    final list = find
        .descendant(
            of: find.byType(ListView), matching: find.byType(Scrollable))
        .first;

    await tester.scrollUntilVisible(find.text('Load more'), 600,
        scrollable: list, maxScrolls: 200);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(reviews.limits, [100, 200]);
    await tester.scrollUntilVisible(find.text('Comment 129'), 600,
        scrollable: list, maxScrolls: 200);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('deleting a listing removes it from the list without reloading',
      (tester) async {
    final properties = _FakeProperties(
      live: _listing(),
      pages: [
        PropertyPage(items: [_listing()], hasMore: false)
      ],
    );
    await tester.pumpWidget(AdminApp(
      services:
          _services(auth: _FakeAuth(uid: 'admin-1'), properties: properties),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Listings').first);
    await tester.pumpAndSettle();
    expect(find.text('Sunrise Residence'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    await tester
        .tap(find.descendant(of: dialog, matching: find.text('Delete')));
    await tester.pumpAndSettle();

    expect(properties.deleted, ['listing-1']);
    expect(find.text('Sunrise Residence'), findsNothing);
    expect(properties.pageCursors, hasLength(1));
    await tester.pump(const Duration(seconds: 4));
  });

  group('request reports', () {
    Future<(_FakeAdmin, _FakeReports)> open(WidgetTester tester,
        {Booking? stored = _reportedBooking}) async {
      final admin = _FakeAdmin()..accounts = const [_student, _landlord];
      final reports = _FakeReports(requests: [_requestReport]);
      await _openSection(
          tester,
          _services(
              auth: _FakeAuth(uid: 'admin-1'),
              admin: admin,
              reports: reports,
              bookings: _OneBooking(stored)),
          'Reports');
      await tester.tap(find.text('Request reports'));
      await tester.pumpAndSettle();
      return (admin, reports);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder inDialog(String text) =>
        find.descendant(of: find.byType(Dialog), matching: find.text(text));

    testWidgets('shows the reason, the listing, the notes and both people',
        (tester) async {
      await open(tester);

      expect(find.text('Did not show up'), findsOneWidget);
      expect(find.text('Sunrise Residence'), findsOneWidget);
      expect(find.text('"Rude notes."'), findsOneWidget);
      expect(find.text('Reported by Hana Adel Abdelrahman'), findsOneWidget);
      expect(find.textContaining('Reported account:'), findsOneWidget);
    });

    testWidgets(
        'Remove request confirms first, then removes it and resolves the report',
        (tester) async {
      final (admin, reports) = await open(tester);

      await tap(tester, find.text('Remove request'));
      await tap(tester, inDialog('Cancel'));
      expect(admin.deletedBookings, isEmpty);
      expect(reports.resolvedRequests, isEmpty);

      await tap(tester, find.text('Remove request'));
      await tap(tester, inDialog('Remove request').last);
      expect(admin.deletedBookings, ['booking-1']);
      expect(reports.resolvedRequests, [_requestReport.id]);
      // The toast ends.
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('a request that is gone only has its report resolved',
        (tester) async {
      final (admin, reports) = await open(tester, stored: null);

      await tap(tester, find.text('Remove request'));
      expect(admin.deletedBookings, isEmpty);
      expect(reports.resolvedRequests, [_requestReport.id]);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('Dismiss keeps the request and is logged', (tester) async {
      final (admin, reports) = await open(tester);

      await tap(tester, find.text('Dismiss'));
      expect(admin.deletedBookings, isEmpty);
      expect(reports.dismissedRequests, [_requestReport.id]);
      expect(admin.entries.last.action, AdminAction.bookingReportDismissed);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('the animated start', () {
    const mark = ValueKey('splash-mark');
    bool showing(WidgetTester tester) => find.byKey(mark).evaluate().isNotEmpty;

    Future<void> run(WidgetTester tester, int milliseconds) async {
      for (var left = milliseconds; left > 0; left -= 16) {
        await tester.pump(Duration(milliseconds: left < 16 ? left : 16));
      }
    }

    // ignore: invalid_use_of_visible_for_testing_member
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets(
        'waits for the account check, then fades into the dashboard, once',
        (tester) async {
      final admin = _SlowAccessCheck();
      await tester.pumpWidget(AdminApp(
          services: _services(auth: _FakeAuth(uid: 'admin-1'), admin: admin),
          splash: true));
      await tester.pump();
      expect(find.text('Administration'), findsOneWidget);
      await run(tester, 3000);
      expect(showing(tester), isTrue,
          reason: 'the account is still being checked');

      admin.answer.complete(true);
      await run(tester, LaunchSplash.fade.inMilliseconds + 120);
      expect(showing(tester), isFalse);
      expect(find.byType(AdminShell), findsOneWidget);

      await tester.pumpAndSettle();
      await tester.tap(find.text('Users').first);
      await tester.pumpAndSettle();
      expect(showing(tester), isFalse);
    });

    testWidgets('leads to sign-in when signed out', (tester) async {
      await tester.pumpWidget(
          AdminApp(services: _services(auth: _FakeAuth()), splash: true));
      await tester.pump();
      await run(tester, 1900);
      expect(showing(tester), isTrue);
      await run(tester, 200 + LaunchSplash.fade.inMilliseconds + 80);
      expect(showing(tester), isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('leads to the email step for an unverified account',
        (tester) async {
      await tester.pumpWidget(AdminApp(
          services: _services(auth: _FakeAuth(uid: 'admin-1', verified: false)),
          splash: true));
      await tester.pumpAndSettle();
      expect(showing(tester), isFalse);
      expect(find.text('Send verification email'), findsOneWidget);
    });

    testWidgets('is only there when asked for', (tester) async {
      await tester.pumpWidget(AdminApp(services: _services(auth: _FakeAuth())));
      expect(find.byType(LaunchSplash), findsNothing);
      await tester.pumpAndSettle();
    });
  });
}
