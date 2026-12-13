import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

// What a refused write says: the account's own reason when it can know one, and otherwise only what
// the server said. And the wait between two verification emails.

class _Users extends FakeUserRepository {
  AccountRestriction? restricted;
  bool unreachable = false;
  int asked = 0;

  @override
  Future<AccountRestriction?> restriction(String uid) async {
    asked++;
    if (unreachable) throw StateError('network down');
    return restricted;
  }
}

final _denied = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');

/// Every write is refused.
class _Bookings extends FakeBookingRepository {
  @override
  Future<String> create(Booking booking) async => throw const AppFailure('no', code: FailureCodes.notAccepted);

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
          {required String updatedBy, String? date, String? timeSlot, String? rejectReason, String? rejectNote}) async =>
      throw _denied;
}

class _Chat extends FakeChatRepository {
  @override
  Future<void> send(ChatMessage message) async => throw const AppFailure('no', code: FailureCodes.notAccepted);
}

class _Reviews extends FakeReviewRepository {
  @override
  Future<void> add(Review review) async => throw _denied;
}

class _Reports extends FakeReportRepository {
  @override
  Future<void> submit(Report report) async =>
      throw const AppFailure('already', code: FailureCodes.alreadyReported);

  @override
  Future<void> submitMessage(MessageReport report) async =>
      throw const AppFailure('already', code: FailureCodes.messageAlreadyReported);

  @override
  Future<void> submitReview(ReviewReport report) async =>
      throw const AppFailure('already', code: FailureCodes.reviewAlreadyReported);
}

class _Properties extends FakePropertyRepository {
  @override
  Future<String> save(Property property, {bool keepBeds = false}) async => throw _denied;

  @override
  Future<String> uploadPhoto({required String landlordId, required List<int> bytes, required String fileName}) async =>
      throw FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');

  @override
  Future<void> setAvailability(String propertyId, AvailabilityStatus status,
      {int? availableBeds, String? Function()? availableFrom}) async =>
      throw _denied;
}

Matcher _code(String code) => throwsA(isA<AppFailure>().having((f) => f.code, 'code', code));

void main() {
  late _Users users;
  late FakeVerificationRepository verifications;
  late UniStayActions actions;

  setUp(() {
    users = _Users();
    verifications = FakeVerificationRepository();
    actions = UniStayActions(buildServices(
      users: users,
      bookings: _Bookings(),
      chat: _Chat(),
      reviews: _Reviews(),
      reports: _Reports(),
      properties: _Properties(),
      verifications: verifications,
    ));
  });

  const message = ChatMessage(
    id: 'm1',
    threadId: 'p__a__b',
    propertyId: 'p',
    propertyTitle: 'P',
    senderId: 'b',
    senderName: 'B',
    receiverId: 'a',
    receiverName: 'A',
    text: 'hi',
    createdAt: 1,
    read: false,
  );

  /// Every write the app can have refused.
  Map<String, Future<void> Function()> writes() => {
        'a booking': () => actions.createBooking(
            me: studentProfile,
            property: sampleListing(),
            kind: BookingKind.visit,
            date: '2099-01-01',
            timeSlot: '10:00 AM',
            notes: ''),
        'a reschedule': () => actions.updateBookingStatus(
            me: studentProfile,
            booking: const Booking(
              id: 'b1',
              propertyId: 'p',
              propertyTitle: 'P',
              propertyPhoto: '',
              propertyRent: 1,
              studentId: 'student-1',
              studentName: 'S',
              studentPhone: '',
              landlordId: 'l',
              kind: BookingKind.visit,
              date: '2099-01-01',
              timeSlot: '10:00 AM',
              roomOption: '',
              notes: '',
              status: BookingStatus.pending,
              createdAt: 1,
              studentVerified: false,
            ),
            status: BookingStatus.pending),
        'a message': () => actions.sendMessage(
            me: studentProfile,
            threadId: 'p__a__b',
            propertyId: 'p',
            propertyTitle: 'P',
            receiverId: 'a',
            receiverName: 'A',
            text: 'hi'),
        'a review': () => actions.addReview(me: studentProfile, property: sampleListing(), stars: 5, comment: 'ok'),
        'a listing report': () => actions.reportListing(studentProfile, sampleListing(), 'Spam'),
        'a message report': () => actions.reportMessage(studentProfile, message, 'Spam'),
        'a review report': () => actions.reportReview(
            studentProfile,
            const Review(
              id: 'p__x',
              propertyId: 'p',
              userId: 'x',
              userName: 'X',
              rating: 1,
              categories: ReviewCategories.uniform(1),
              comment: 'bad',
              createdAt: 1,
            ),
            'Spam'),
        'a listing': () => actions.saveProperty(studentProfile, sampleListing(), isEdit: true),
        'a photo': () => actions.uploadPhoto('l', bytes: const [1], fileName: 'a.jpg'),
        'an availability change': () => actions.setAvailability('l', 'p', AvailabilityStatus.fullyBooked),
      };

  test('a suspended account is told so, whatever it tried', () async {
    users.restricted = AccountRestriction.suspended;
    for (final MapEntry(:key, :value) in writes().entries) {
      await expectLater(value(), _code(FailureCodes.accountSuspended), reason: key);
    }
  });

  test('an account that has to wait after too many writes is told so', () async {
    users.restricted = AccountRestriction.rateLimited;
    for (final MapEntry(:key, :value) in writes().entries) {
      await expectLater(value(), _code(FailureCodes.rateLimited), reason: key);
    }
  });

  test('with no restriction of its own, the refusal stays as it was: nothing tells of a block', () async {
    for (final MapEntry(:key, :value) in writes().entries) {
      await expectLater(
        value(),
        throwsA(predicate((e) =>
            (e is FirebaseException && (e.code == 'permission-denied' || e.code == 'unauthorized')) ||
            (e is AppFailure &&
                e.code != FailureCodes.accountSuspended &&
                e.code != FailureCodes.rateLimited &&
                !e.message.toLowerCase().contains('block')))),
        reason: key,
      );
    }
    expect(users.asked, writes().length);
  });

  test('nor when the account cannot be looked up', () async {
    users.unreachable = true;
    await expectLater(writes()['a message']!(), _code(FailureCodes.notAccepted));
    await expectLater(writes()['a review']!(), throwsA(isA<FirebaseException>()));
  });

  test('a refusal that needing approval explains says that', () async {
    // The check before the write could not read the setting; after the refusal it can.
    var calls = 0;
    final record = FakeVerificationRepository(enforced: true);
    final flaky = _Flaky(record, () => calls++ == 0);
    final guarded = UniStayActions(buildServices(users: users, reviews: _Reviews(), verifications: flaky));
    await expectLater(
        guarded.addReview(me: studentProfile, property: sampleListing(), stars: 5, comment: 'ok'),
        _code(FailureCodes.verificationRequired));
  });

  test('cancelling a request is never explained: neither reason refuses it', () async {
    users.restricted = AccountRestriction.suspended;
    await expectLater(
        actions.updateBookingStatus(
            me: studentProfile,
            booking: const Booking(
              id: 'b1',
              propertyId: 'p',
              propertyTitle: 'P',
              propertyPhoto: '',
              propertyRent: 1,
              studentId: 'student-1',
              studentName: 'S',
              studentPhone: '',
              landlordId: 'l',
              kind: BookingKind.visit,
              date: '2099-01-01',
              timeSlot: '10:00 AM',
              roomOption: '',
              notes: '',
              status: BookingStatus.pending,
              createdAt: 1,
              studentVerified: false,
            ),
            status: BookingStatus.cancelled),
        throwsA(isA<FirebaseException>()));
    expect(users.asked, 0);
  });

  group('the verification email', () {
    var now = DateTime(2026, 11, 30, 12);
    late FakeAuthRepository auth;
    late UniStayServices services;

    setUp(() {
      now = DateTime(2026, 11, 30, 12);
      auth = FakeAuthRepository()..emitUid('student-1');
      services = buildServices(auth: auth, verificationEmail: ResendCooldown(clock: () => now));
    });

    test('is sent at most once in 60 seconds for each account', () async {
      expect(await services.actions.resendVerificationEmail(), isTrue);
      now = now.add(const Duration(seconds: 59, milliseconds: 500));
      expect(services.verificationEmail.secondsLeft('student-1'), 1);
      expect(await services.actions.resendVerificationEmail(), isFalse);
      expect(auth.verificationEmailsSent, 1);

      now = now.add(const Duration(milliseconds: 500));
      expect(await services.actions.resendVerificationEmail(), isTrue);
      expect(auth.verificationEmailsSent, 2);

      auth.emitUid('other');
      expect(await services.actions.resendVerificationEmail(), isTrue);
    });

    test('a send that fails starts no wait; one refused as too many does', () async {
      final failing = _FailingAuth()..emitUid('student-1');
      final other = buildServices(auth: failing, verificationEmail: ResendCooldown(clock: () => now));
      await expectLater(other.actions.resendVerificationEmail(), throwsA(isA<AppFailure>()));
      expect(other.verificationEmail.secondsLeft('student-1'), 0);

      failing.code = FailureCodes.tooManyAttempts;
      await expectLater(other.actions.resendVerificationEmail(), throwsA(isA<AppFailure>()));
      expect(other.verificationEmail.secondsLeft('student-1'), 60);
    });

    test('a clock set back does not lengthen the wait', () {
      services.verificationEmail.start('student-1');
      now = now.subtract(const Duration(hours: 1));
      expect(services.verificationEmail.secondsLeft('student-1'), 60);
    });
  });

  group('the landlord contact', () {
    const landlord = UserProfile(id: 'landlord-1', name: 'L', email: 'l@x.com', role: UserRole.landlord);

    test('the listings that could not be updated are returned', () async {
      final properties = FakePropertyRepository()..contactFailures = ['Old Flat'];
      final result = await UniStayActions(buildServices(properties: properties)).syncListingContact(landlord);
      expect(result, ['Old Flat']);
    });

    test('null when the listings could not be read', () async {
      final properties = FakePropertyRepository()..failContactSync = true;
      expect(await UniStayActions(buildServices(properties: properties)).syncListingContact(landlord), isNull);
    });
  });

  test('the sample listings load no photo or video from elsewhere', () {
    final samples = sampleProperties(studentProfile);
    expect(samples, isNotEmpty);
    for (final p in samples) {
      expect(p.photos, isEmpty, reason: p.title);
      expect(p.videoUrl, isNull, reason: p.title);
    }
  });
}

/// Fails the enforcement lookup while [fail] says so.
class _Flaky extends FakeVerificationRepository {
  _Flaky(this.inner, this.fail) : super(enforced: true);

  final FakeVerificationRepository inner;
  final bool Function() fail;

  @override
  Future<bool> isEnforced() async {
    if (fail()) throw StateError('network down');
    return true;
  }
}

class _FailingAuth extends FakeAuthRepository {
  String code = FailureCodes.networkFailed;

  @override
  Future<void> sendEmailVerification() async => throw AppFailure('no', code: code);
}
