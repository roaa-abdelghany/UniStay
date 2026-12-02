// The actions that need approval while verification is enforced, and sending documents.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

final _refused = throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.verificationRequired));
final _incomplete = throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.verificationDocuments));

const _landlord = UserProfile(id: 'landlord-1', name: 'Hana Adel', email: 'hana@example.com', role: UserRole.landlord);

Verification _record(VerificationStatus status) =>
    Verification(userId: 'student-1', role: UserRole.student, status: status);

VerificationAttachment _file(VerificationDocumentKind kind, [String name = 'IMG_1.JPG']) =>
    VerificationAttachment(kind: kind, fileName: name, bytes: Uint8List(4));

void main() {
  final now = DateTime(2026, 11, 28, 10);

  late FakeAuthRepository auth;
  late FakeBookingRepository bookings;
  late FakeReviewRepository reviews;
  late FakeChatRepository chat;
  late _Listings properties;
  late FakeVerificationRepository verifications;
  late UniStayActions actions;

  setUp(() {
    auth = FakeAuthRepository();
    bookings = FakeBookingRepository();
    reviews = FakeReviewRepository();
    chat = FakeChatRepository();
    properties = _Listings();
    verifications = FakeVerificationRepository();
    actions = UniStayActions(
      buildServices(
        auth: auth,
        bookings: bookings,
        reviews: reviews,
        chat: chat,
        properties: properties,
        verifications: verifications,
      ),
      clock: () => now,
    );
  });

  // Each gated action, with what it wrote.
  final gated = <String, (Future<void> Function(), List<Object?> Function())>{
    'a visit request': (
      () => actions.createBooking(
          me: studentProfile,
          property: sampleListing(),
          kind: BookingKind.visit,
          date: '2026-12-01',
          timeSlot: '10:00 AM',
          notes: ''),
      () => bookings.created,
    ),
    'a move-in request': (
      () => actions.createBooking(
          me: studentProfile,
          property: sampleListing(),
          kind: BookingKind.booking,
          date: '2026-12-01',
          timeSlot: Booking.moveInSlot,
          durationMonths: 9,
          notes: ''),
      () => bookings.created,
    ),
    'a message': (
      () => actions.sendMessage(
          me: studentProfile,
          threadId: 't',
          propertyId: 'listing-1',
          propertyTitle: 'Sunrise',
          receiverId: 'landlord-1',
          receiverName: 'Landlord',
          text: 'hi'),
      () => chat.sent,
    ),
    'a new listing': (
      () => actions.saveProperty(_landlord, sampleListing(id: ''), isEdit: false),
      () => properties.saved,
    ),
    'a review': (
      () => actions.addReview(me: studentProfile, property: sampleListing(), stars: 4, comment: 'Good'),
      () => reviews.added,
    ),
  };

  for (final MapEntry(key: what, value: (act, written)) in gated.entries) {
    group(what, () {
      test('is refused with a clear message while enforced and not approved', () async {
        verifications.enforced = true;
        // An approval past its end is refused before anyone marks it expired.
        verifications.record = const Verification(
            userId: 'student-1', role: UserRole.student, status: VerificationStatus.approved, expiresAt: 1);
        await expectLater(act(), _refused);
        expect(written(), isEmpty);
        for (final status in [null, ...VerificationStatus.values.where((s) => s != VerificationStatus.approved)]) {
          verifications.record = status == null ? null : _record(status);
          await expectLater(act(), _refused, reason: '$status');
        }
        expect(written(), isEmpty);
      });

      test('goes ahead for an approval that has not reached its end', () async {
        verifications
          ..enforced = true
          ..record = Verification(
              userId: 'student-1',
              role: UserRole.student,
              status: VerificationStatus.approved,
              expiresAt: now.millisecondsSinceEpoch + 1);
        await act();
        expect(written(), hasLength(1));
      });

      test('goes ahead for an approved account while enforced', () async {
        verifications
          ..enforced = true
          ..record = _record(VerificationStatus.approved);
        await act();
        expect(written(), hasLength(1));
      });

      test('needs nothing while enforcement is off', () async {
        await act();
        expect(written(), hasLength(1));
      });

      test('is left to the rules when the status cannot be read', () async {
        verifications
          ..enforced = true
          ..unreachable = true;
        await act();
        expect(written(), hasLength(1));
      });
    });
  }

  test('editing a listing needs no approval', () async {
    verifications.enforced = true;
    await actions.saveProperty(_landlord, sampleListing(), isEdit: true);
    expect(properties.saved, hasLength(1));
  });

  test('cancelling and answering requests need no approval', () async {
    verifications.enforced = true;
    await actions.updateBookingStatus(me: studentProfile, booking: sampleBooking(), status: BookingStatus.cancelled);
    await actions.updateBookingStatus(me: _landlord, booking: sampleBooking(), status: BookingStatus.accepted);
    expect(bookings.statusUpdates, hasLength(2));
  });

  group('submitVerification', () {
    test('uploads each image under its kind and sends a pending record with the paths', () async {
      await actions.submitVerification(_landlord, [
        _file(VerificationDocumentKind.nationalId, 'front.JPG'),
        _file(VerificationDocumentKind.nationalId, 'back.png'),
        _file(VerificationDocumentKind.rightToRent, 'my lease.webp'),
      ]);

      final stamp = now.millisecondsSinceEpoch;
      expect(verifications.uploads, [
        'verification_docs/landlord-1/national-id-$stamp-0.jpg',
        'verification_docs/landlord-1/national-id-$stamp-1.png',
        'verification_docs/landlord-1/right-to-rent-$stamp-2.webp',
      ]);
      final sent = verifications.submitted.single;
      expect(sent.toMap(), {
        'role': 'landlord',
        'status': 'pending',
        'fullName': 'Hana Adel',
        'documents': verifications.uploads,
        'note': '',
        'submittedAt': stamp,
        'reviewedAt': 0,
        'reviewedBy': '',
      });
      for (final path in sent.documents) {
        expect(Verification.isDocumentPath(path, 'landlord-1'), isTrue);
      }
    });

    test('a student needs one of enrolment proof or student ID', () async {
      await actions.submitVerification(studentProfile, [_file(VerificationDocumentKind.studentId)]);
      expect(verifications.submitted.single.documents, hasLength(1));
    });

    test('refuses missing, too many or the wrong kind of documents before uploading', () async {
      await expectLater(actions.submitVerification(studentProfile, []), _incomplete);
      await expectLater(
          actions.submitVerification(studentProfile, [_file(VerificationDocumentKind.nationalId)]), _incomplete);
      await expectLater(
          actions.submitVerification(_landlord, [_file(VerificationDocumentKind.nationalId)]), _incomplete);
      await expectLater(
          actions.submitVerification(
              studentProfile, List.generate(5, (_) => _file(VerificationDocumentKind.studentId))),
          _incomplete);
      expect(verifications.uploads, isEmpty);
      expect(verifications.submitted, isEmpty);
    });

    test('needs a verified email', () async {
      auth.verified = false;
      await expectLater(
        actions.submitVerification(studentProfile, [_file(VerificationDocumentKind.studentId)]),
        throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.verifyEmailFirst)),
      );
      expect(verifications.uploads, isEmpty);
    });

    test('a retry uploads only what is not stored yet', () async {
      verifications.failUploadAt = 1;
      final files = [
        _file(VerificationDocumentKind.enrolment),
        _file(VerificationDocumentKind.studentId),
      ];
      await expectLater(actions.submitVerification(studentProfile, files), throwsStateError);
      expect(verifications.submitted, isEmpty);

      await actions.submitVerification(studentProfile, files);
      expect(verifications.uploads, hasLength(2));
      expect(verifications.submitted.single.documents, verifications.uploads);
    });
  });
}

class _Listings extends FakePropertyRepository {
  final saved = <Property>[];

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    saved.add(property);
    return 'saved';
  }
}
