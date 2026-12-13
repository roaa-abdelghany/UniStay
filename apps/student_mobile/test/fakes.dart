import 'dart:async';

import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// Hand-written in-memory fakes for the repository contracts used by the student screens.
// Members a test does not exercise go through noSuchMethod, so an unexpected call fails loudly.

class FakeAuthRepository implements AuthRepository {
  final _uids = StreamController<String?>.broadcast();
  String? _currentUid;

  void emitUid(String? uid) {
    _currentUid = uid;
    _uids.add(uid);
  }

  @override
  Stream<String?> authStateChanges() => _uids.stream;

  @override
  String? get currentUserId => _currentUid;

  @override
  bool get isEmailVerified => true;

  @override
  String? get currentEmail => studentProfile.email;

  @override
  Future<void> signOut() async => emitUid(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.profile});

  final UserProfile? profile;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(profile);

  @override
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async {}

  @override
  Future<void> saveHistory(String uid, {List<String>? recentlyViewed, List<String>? recentSearches}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Serves [listings] from memory. Search applies the same client filters the app uses, in one page.
class FakePropertyRepository implements PropertyRepository {
  FakePropertyRepository({this.listings = const [], this.phones = const {}, this.phoneChanges});

  final List<Property> listings;

  /// The phone number the student may read, by listing id; none for a listing without a stay.
  final Map<String, String> phones;

  /// Numbers that become readable (or not) after the first answer.
  final Stream<String?>? phoneChanges;

  /// The listings and students [watchContactPhone] was asked about.
  final phoneAsked = <(String, String)>[];

  @override
  Stream<String?> watchContactPhone(String propertyId, String studentId) async* {
    phoneAsked.add((propertyId, studentId));
    yield phones[propertyId];
    final changes = phoneChanges;
    if (changes != null) yield* changes;
  }

  Property? _find(String id) {
    for (final p in listings) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Stream<Property?> watchById(String id) => Stream.value(_find(id));

  @override
  Future<Property?> getById(String id) async => _find(id);

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async =>
      PropertyPage(items: queryProperties(listings, search: text, filters: filters), hasMore: false);

  @override
  Future<List<Property>> featured({int limit = 10}) async => [
        for (final p in listings)
          if (p.featured) p,
      ];

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) async => [
        for (final p in listings)
          if (university == null || p.university == university) p,
      ];

  @override
  Future<List<Property>> byIds(List<String> ids) async => [
        for (final id in ids)
          if (_find(id) != null) _find(id)!,
      ];

  @override
  Future<void> incrementViews(String propertyId, String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A property repository whose [search] is scripted by the test. Every call is recorded.
class ScriptedSearchRepository implements PropertyRepository {
  ScriptedSearchRepository(this.onSearch);

  final Future<PropertyPage> Function(String text, Object? cursor, int call) onSearch;
  final calls = <({String text, Object? cursor})>[];

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) {
    calls.add((text: text, cursor: cursor));
    return onSearch(text, cursor, calls.length);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeReviewRepository implements ReviewRepository {
  FakeReviewRepository({this.reviews = const [], this.eligible = true, this.failEligibility = false});

  final List<Review> reviews;
  final added = <Review>[];

  /// What [canReview] answers: whether the student has a stay that has begun.
  final bool eligible;

  /// Makes [canReview] fail, as without a connection.
  final bool failEligibility;

  /// The listings and students [canReview] was asked about.
  final asked = <(String, String)>[];

  @override
  Future<bool> canReview(String propertyId, String userId) async {
    asked.add((propertyId, userId));
    if (failEligibility) throw StateError('unavailable');
    return eligible;
  }

  @override
  Stream<List<Review>> watchForProperty(String propertyId, {int limit = 0}) => Stream.value(reviews);

  @override
  Future<void> add(Review review) async => added.add(review);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeBookingRepository implements BookingRepository {
  FakeBookingRepository({this.bookings = const []});

  final List<Booking> bookings;
  final created = <Booking>[];

  /// The ids and statuses [updateStatus] was asked for.
  final updated = <(String, BookingStatus)>[];

  @override
  Future<List<Booking>> pendingBetween(String studentId, String landlordId) async => [
        for (final b in bookings)
          if (b.studentId == studentId && b.landlordId == landlordId && b.status == BookingStatus.pending) b,
      ];

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
          {required String updatedBy, String? date, String? timeSlot, String? rejectReason, String? rejectNote}) async =>
      updated.add((bookingId, status));

  @override
  Stream<List<Booking>> watchForStudent(String studentId, {int limit = 0}) => Stream.value(bookings);

  @override
  Stream<Booking?> watchById(String bookingId) =>
      Stream.value(bookings.where((b) => b.id == bookingId).firstOrNull);

  @override
  Future<String> create(Booking booking) async {
    created.add(booking);
    return 'new-${created.length}';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Push is never used by these screens; a no-op keeps the services complete.
class NoopPushGateway implements PushGateway {
  @override
  Future<PushOutcome> enable(String uid) async => PushOutcome.registered;

  @override
  Future<bool> isPermissionBlocked() async => false;

  @override
  Future<void> disable(String uid) async {}

  @override
  Future<void> invalidate() async {}

  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => const Stream.empty();

  @override
  Stream<PushTarget> get opened => const Stream.empty();
}

/// The block list, live. Of the rest of the chat, only blocking looks for unread messages.
class FakeChatRepository implements ChatRepository {
  FakeChatRepository({List<BlockedUser> blocked = const []}) : blocked = [...blocked];

  final List<BlockedUser> blocked;
  final _changes = StreamController<List<BlockedUser>>.broadcast();

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) async* {
    yield [...blocked];
    yield* _changes.stream;
  }

  @override
  Future<void> block(String uid, BlockedUser other) async {
    blocked.add(other);
    _changes.add([...blocked]);
  }

  @override
  Future<void> unblock(String uid, String otherId) async {
    blocked.removeWhere((b) => b.id == otherId);
    _changes.add([...blocked]);
  }

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedNotifications implements NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Takes review reports; a second one on the same review is refused, as the server does.
class FakeReportRepository implements ReportRepository {
  final reviewReports = <ReviewReport>[];

  @override
  Future<void> submitReview(ReviewReport report) async {
    if (reviewReports.any((r) => r.id == report.id)) {
      throw const AppFailure('already reported', code: FailureCodes.reviewAlreadyReported);
    }
    reviewReports.add(report);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedAdmin implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedDevices implements DeviceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UniStayServices buildServices({
  FakeAuthRepository? auth,
  FakeUserRepository? users,
  PropertyRepository? properties,
  FakeReviewRepository? reviews,
  FakeBookingRepository? bookings,
  AssistantRepository? assistant,
  FakeChatRepository? chat,
  VerificationRepository? verifications,
  NotificationRepository? notifications,
  FakeReportRepository? reports,
  RouteRepository? routes,
  LandlordContactRepository? landlordContact,
}) =>
    UniStayServices(
      routes: routes,
      landlordContact: landlordContact,
      assistant: assistant,
      verifications: verifications,
      auth: auth ?? FakeAuthRepository(),
      users: users ?? FakeUserRepository(),
      properties: properties ?? FakePropertyRepository(),
      reviews: reviews ?? FakeReviewRepository(),
      bookings: bookings ?? FakeBookingRepository(),
      chat: chat ?? FakeChatRepository(),
      notifications: notifications ?? _UnusedNotifications(),
      reports: reports ?? FakeReportRepository(),
      admin: _UnusedAdmin(),
      devices: _UnusedDevices(),
      push: NoopPushGateway(),
    );

const studentProfile = UserProfile(
  id: 'student-1',
  name: 'Sara Adel',
  email: 'sara@example.com',
  role: UserRole.student,
  phone: '0100000000',
  favorites: [],
);

Property sampleListing({
  String id = 'listing-1',
  String landlordId = 'landlord-1',
  String title = 'Sunrise Residence',
  bool featured = false,
  AvailabilityStatus availability = AvailabilityStatus.available,
  double? lat,
  double? lng,
}) =>
    Property(
      id: id,
      title: title,
      address: 'Al-Hosary',
      area: 'Al-Hosary',
      university: '6th of October University',
      distanceKm: 0.6,
      monthlyRent: 3800,
      deposit: 3800,
      additionalCosts: '',
      type: PropertyType.privateRoom,
      gender: GenderPref.any,
      furnished: true,
      rooms: 3,
      availableBeds: 2,
      availability: availability,
      featured: featured,
      rating: 0,
      reviewCount: 0,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: const [],
      photos: const [],
      lat: lat,
      lng: lng,
      landlordId: landlordId,
      landlordName: 'Landlord',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

/// A visit request by [studentId] for [propertyId] on [date] (yyyy-MM-dd).
Booking sampleVisit({
  String propertyId = 'listing-1',
  String studentId = 'student-1',
  String date = '2099-12-01',
  String landlordId = 'landlord-1',
}) =>
    Booking(
      id: 'existing-1',
      propertyId: propertyId,
      propertyTitle: 'Sunrise Residence',
      propertyPhoto: '',
      propertyRent: 3800,
      studentId: studentId,
      studentName: 'Sara Adel',
      studentPhone: '',
      landlordId: landlordId,
      kind: BookingKind.visit,
      date: date,
      timeSlot: '10:00 AM',
      roomOption: 'Private Room',
      notes: '',
      status: BookingStatus.pending,
      createdAt: 0,
    );

Review sampleReview({
  required String userId,
  int rating = 4,
  bool verifiedStudent = false,
  String userName = 'Omar',
}) =>
    Review(
      id: 'listing-1__$userId',
      propertyId: 'listing-1',
      userId: userId,
      userName: userName,
      userAvatarUrl: null,
      rating: rating,
      categories: ReviewCategories.uniform(rating.toDouble()),
      comment: 'Quiet and clean.',
      createdAt: 0,
      verifiedStudent: verifiedStudent,
    );
