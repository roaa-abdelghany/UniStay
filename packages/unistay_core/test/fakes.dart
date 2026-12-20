import 'dart:async';
import 'dart:typed_data';

import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// Hand-written in-memory fakes for the repository contracts. Members a test does
// not exercise go through noSuchMethod, so an unexpected call fails loudly.

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.log, this.verified = true, this.email = 'sara@cu.edu.eg'});

  /// Shared ordering log, for tests that check which call came first.
  final List<String>? log;

  /// What the account reports for `isEmailVerified`.
  bool verified;
  String? email;

  final _uids = StreamController<String?>.broadcast();
  String? _currentUid;
  int signOutCalls = 0;
  final passwordChanges = <String>[];

  @override
  Future<void> changePassword(String newPassword) async => passwordChanges.add(newPassword);
  int verificationEmailsSent = 0;

  /// Simulates Firebase reporting a sign-in (or, with null, a sign-out).
  void emitUid(String? uid) {
    _currentUid = uid;
    _uids.add(uid);
  }

  @override
  Stream<String?> authStateChanges() => _uids.stream;

  @override
  String? get currentUserId => _currentUid;

  @override
  String? get currentEmail => email;

  @override
  bool get isEmailVerified => verified;

  @override
  Future<void> sendEmailVerification() async => verificationEmailsSent++;

  @override
  Future<bool> reloadEmailVerification() async => verified;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    log?.add('signOut');
    emitUid(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.profile, this.log});

  /// What `watchProfile` emits, once. Null simulates a missing profile document.
  final UserProfile? profile;

  /// Shared ordering log, for tests that check which call came first.
  final List<String>? log;

  /// Makes [saveHistory] never complete, like a write made while offline.
  bool hangOnSaveHistory = false;
  final setFavoriteCalls = <(String uid, String propertyId, bool favorite)>[];
  final savedProfiles = <UserProfile>[];

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(profile);

  @override
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async {
    setFavoriteCalls.add((uid, propertyId, favorite));
  }

  @override
  Future<void> saveProfile(UserProfile profile) async => savedProfiles.add(profile);

  final languageWrites = <(String uid, String code)>[];

  @override
  Future<void> saveLanguage(String uid, String code) async => languageWrites.add((uid, code));

  final repairs = <(String uid, List<String> favorites)>[];

  /// When set, [repairFavorites] fails with it.
  Object? repairFailure;

  @override
  Future<void> repairFavorites(String uid, List<String> favorites) async {
    repairs.add((uid, favorites));
    if (repairFailure != null) throw repairFailure!;
  }

  final historyWrites = <List<String>?>[];

  @override
  Future<void> saveHistory(String uid, {List<String>? recentlyViewed, List<String>? recentSearches}) async {
    historyWrites.add(recentlyViewed);
    log?.add('saveHistory');
    if (hangOnSaveHistory) await Completer<void>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePropertyRepository implements PropertyRepository {
  FakePropertyRepository({this.log});

  /// Shared ordering log, for tests that check which call came first.
  final List<String>? log;

  /// Makes [incrementViews] never complete, like a write made while offline.
  bool hangOnIncrementViews = false;

  /// Makes [incrementViews] throw.
  bool failIncrementViews = false;

  final viewed = <String>[];
  final viewedBy = <String>[];
  final contactSyncedFor = <String>[];

  /// The stored listing [getById] returns; null for none.
  Property? stored;

  @override
  Future<Property?> getById(String id) async => stored;

  /// Makes [updateLandlordContact] throw, to check that callers swallow it.
  bool failContactSync = false;

  @override
  Future<void> incrementViews(String propertyId, String uid) async {
    viewed.add(propertyId);
    viewedBy.add(uid);
    log?.add('incrementViews');
    if (failIncrementViews) throw StateError('network down');
    if (hangOnIncrementViews) await Completer<void>().future;
  }

  /// The titles [updateLandlordContact] reports as not updated.
  List<String> contactFailures = const [];

  @override
  Future<List<String>> updateLandlordContact(UserProfile landlord) async {
    if (failContactSync) throw StateError('network down');
    contactSyncedFor.add(landlord.id);
    return contactFailures;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeReviewRepository implements ReviewRepository {
  final added = <Review>[];

  /// What [delete] reports: false when the review was already gone.
  bool deleteFinds = true;

  @override
  Future<void> add(Review review) async => added.add(review);

  @override
  Future<bool> delete(Review review) async => deleteFinds;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeBookingRepository implements BookingRepository {
  final created = <Booking>[];
  final statusUpdates = <({String id, BookingStatus status, String updatedBy})>[];

  /// What [pendingBetween] returns.
  List<Booking> pending = const [];

  /// Makes [updateStatus] throw, like the rules refusing a rejection by an unverified landlord.
  bool refuseUpdates = false;

  @override
  Future<String> create(Booking booking) async {
    created.add(booking);
    return 'new-${created.length}';
  }

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
      {required String updatedBy, String? date, String? timeSlot, String? rejectReason, String? rejectNote}) async {
    if (refuseUpdates) throw StateError('permission-denied');
    statusUpdates.add((id: bookingId, status: status, updatedBy: updatedBy));
  }

  @override
  Future<List<Booking>> pendingBetween(String studentId, String landlordId) async => pending;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeVerificationRepository implements VerificationRepository {
  FakeVerificationRepository({this.enforced = false, this.record});

  bool enforced;

  /// What [find] returns: null for an account without a record.
  Verification? record;

  /// Makes both lookups throw, as when offline with nothing cached.
  bool unreachable = false;

  /// Makes the upload of this many-th file (from 0) fail, once.
  int? failUploadAt;
  final uploads = <String>[];
  final submitted = <Verification>[];

  @override
  Future<bool> isEnforced() async {
    if (unreachable) throw StateError('network down');
    return enforced;
  }

  @override
  Future<Verification?> find(String userId) async {
    if (unreachable) throw StateError('network down');
    return record;
  }

  @override
  Future<String> uploadDocument({required String userId, required String fileName, required List<int> bytes}) async {
    if (failUploadAt == uploads.length) {
      failUploadAt = null;
      throw StateError('network down');
    }
    final path = 'verification_docs/$userId/$fileName';
    uploads.add(path);
    return path;
  }

  @override
  Future<void> submit(Verification verification) async => submitted.add(verification);

  @override
  Future<Uint8List?> documentBytes(String path) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fails on any call: the client must never write inbox notifications.
class FakeNotificationRepository implements NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeChatRepository implements ChatRepository {
  final sent = <ChatMessage>[];
  final blocked = <BlockedUser>[];
  final deletedMessages = <String>[];

  /// Makes [send] fail as when the rules refuse the message.
  bool refuseSends = false;

  /// The record [contact] finds, when it is for the pair asked about.
  ChatContact? record;

  /// The pairs [contact] was asked about.
  final contactAsked = <({String landlordId, String studentId})>[];

  @override
  Future<void> send(ChatMessage message) async {
    if (refuseSends) throw const AppFailure('refused', code: FailureCodes.notAccepted);
    sent.add(message);
  }

  @override
  Future<ChatContact?> contact({required String landlordId, required String studentId}) async {
    contactAsked.add((landlordId: landlordId, studentId: studentId));
    final found = record;
    return found != null && found.landlordId == landlordId && found.studentId == studentId ? found : null;
  }

  @override
  Future<void> block(String uid, BlockedUser other) async => blocked.add(other);

  @override
  Future<void> deleteMessage(String messageId) async => deletedMessages.add(messageId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeReportRepository implements ReportRepository {
  final submitted = <Report>[];
  final submittedMessages = <MessageReport>[];
  final submittedReviews = <ReviewReport>[];

  @override
  Future<void> submit(Report report) async => submitted.add(report);

  @override
  Future<void> submitMessage(MessageReport report) async => submittedMessages.add(report);

  @override
  Future<void> submitReview(ReviewReport report) async => submittedReviews.add(report);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDeviceRepository implements DeviceRepository {
  final registered = <({String uid, String token, String platform})>[];
  final unregistered = <({String uid, String token})>[];

  @override
  Future<void> register(String uid, String token, String platform) async {
    registered.add((uid: uid, token: token, platform: platform));
  }

  @override
  Future<void> unregister(String uid, String token) async {
    unregistered.add((uid: uid, token: token));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePushGateway implements PushGateway {
  FakePushGateway({this.log, this.hangOnDisable = false});

  final List<String>? log;

  /// Makes [disable] never complete, like a delete waiting for an unreachable server.
  final bool hangOnDisable;
  final enabledFor = <String>[];
  final disabledFor = <String>[];
  int invalidations = 0;
  final _foreground = StreamController<({String title, String body, PushTarget? target})>.broadcast();

  /// What [enable] reports.
  PushOutcome outcome = PushOutcome.registered;

  /// What [isPermissionBlocked] reports.
  bool permissionBlocked = false;

  @override
  Future<PushOutcome> enable(String uid) async {
    enabledFor.add(uid);
    log?.add('enable:$uid');
    return outcome;
  }

  @override
  Future<bool> isPermissionBlocked() async => permissionBlocked;

  @override
  Future<void> disable(String uid) async {
    disabledFor.add(uid);
    log?.add('disable:$uid');
    if (hangOnDisable) await Completer<void>().future;
  }

  @override
  Future<void> invalidate() async => invalidations++;

  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => _foreground.stream;

  @override
  Stream<PushTarget> get opened => const Stream.empty();
}

class FakeAdminRepository implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UniStayServices buildServices({
  FakeAuthRepository? auth,
  FakeUserRepository? users,
  FakePropertyRepository? properties,
  FakeReviewRepository? reviews,
  FakeBookingRepository? bookings,
  FakeNotificationRepository? notifications,
  FakeChatRepository? chat,
  FakeReportRepository? reports,
  FakeDeviceRepository? devices,
  FakePushGateway? push,
  FakeVerificationRepository? verifications,
  ResendCooldown? verificationEmail,
  LocalStore? local,
}) =>
    UniStayServices(
      local: local,
      auth: auth ?? FakeAuthRepository(),
      users: users ?? FakeUserRepository(),
      properties: properties ?? FakePropertyRepository(),
      reviews: reviews ?? FakeReviewRepository(),
      bookings: bookings ?? FakeBookingRepository(),
      chat: chat ?? FakeChatRepository(),
      notifications: notifications ?? FakeNotificationRepository(),
      reports: reports ?? FakeReportRepository(),
      admin: FakeAdminRepository(),
      devices: devices ?? FakeDeviceRepository(),
      push: push ?? FakePushGateway(),
      verifications: verifications,
      verificationEmail: verificationEmail,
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
  AvailabilityStatus availability = AvailabilityStatus.available,
}) =>
    Property(
      id: id,
      title: 'Sunrise Residence',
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
      featured: false,
      rating: 0,
      reviewCount: 0,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: const [],
      photos: const [],
      lat: 29.9770,
      lng: 30.9480,
      landlordId: landlordId,
      landlordName: 'Landlord',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

Booking sampleBooking({
  String propertyId = 'listing-1',
  String studentId = 'student-1',
  BookingKind kind = BookingKind.visit,
  String date = '2026-12-01',
  BookingStatus status = BookingStatus.pending,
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
      landlordId: 'landlord-1',
      kind: kind,
      date: date,
      timeSlot: '10:00 AM',
      roomOption: 'Private Room',
      notes: '',
      status: status,
      createdAt: 0,
    );
