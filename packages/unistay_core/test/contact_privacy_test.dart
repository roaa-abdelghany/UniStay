// What a message or a booking says about its listing and its people: the current copies, since the
// rules accept only those; and a landlord's message the server refuses.
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

const _landlord = UserProfile(id: 'landlord-1', name: 'Hana Adel', email: 'h@x.com', role: UserRole.landlord);

const _contact = ChatContact(
  landlordId: 'landlord-1',
  studentId: 'student-1',
  landlordName: 'Hana Renamed',
  studentName: 'Sara Renamed',
  createdAt: 1,
);

/// The stored listing, whose title, rent and photos differ from what a screen still shows.
Property _stored({List<String> photos = const ['https://x.test/now.jpg', 'https://x.test/two.jpg']}) =>
    Property.fromMap('listing-1', {
      ...sampleListing().toMap(),
      'title': 'Renamed Residence',
      'monthlyRent': 4100,
      'photos': photos,
      'landlordName': 'Listed Name',
    });

void main() {
  late FakePropertyRepository properties;
  late FakeChatRepository chat;
  late FakeBookingRepository bookings;
  late UniStayActions actions;

  setUp(() {
    properties = FakePropertyRepository();
    chat = FakeChatRepository();
    bookings = FakeBookingRepository();
    actions = UniStayActions(
      buildServices(properties: properties, chat: chat, bookings: bookings),
      clock: () => DateTime(2026, 11, 28, 10),
    );
  });

  Future<void> send(UserProfile me, {required String to, String name = 'Old Name'}) => actions.sendMessage(
        me: me,
        threadId: 't1',
        propertyId: 'listing-1',
        propertyTitle: 'Old Title',
        receiverId: to,
        receiverName: name,
        text: 'hello',
      );

  group('a message carries the current title and receiver name', () {
    test("a landlord's takes the student's name from the contact", () async {
      properties.stored = _stored();
      chat.record = _contact;
      await send(_landlord, to: 'student-1');

      expect(chat.contactAsked.single, (landlordId: 'landlord-1', studentId: 'student-1'));
      expect(chat.sent.single.propertyTitle, 'Renamed Residence');
      expect(chat.sent.single.receiverName, 'Sara Renamed');
    });

    test("a student's takes the landlord's name from the contact", () async {
      properties.stored = _stored();
      chat.record = _contact;
      await send(studentProfile, to: 'landlord-1');

      expect(chat.contactAsked.single, (landlordId: 'landlord-1', studentId: 'student-1'));
      expect(chat.sent.single.propertyTitle, 'Renamed Residence');
      expect(chat.sent.single.receiverName, 'Hana Renamed');
    });

    test("a student's first message takes the landlord's name from the listing", () async {
      properties.stored = _stored();
      await send(studentProfile, to: 'landlord-1');

      expect(chat.sent.single.receiverName, 'Listed Name');
    });

    test('when nothing can be looked up, what the screen shows is sent', () async {
      await send(studentProfile, to: 'landlord-1', name: 'On Screen');

      expect(chat.sent.single.propertyTitle, 'Old Title');
      expect(chat.sent.single.receiverName, 'On Screen');
    });
  });

  group('a refused message', () {
    test("a landlord is told a reply may need a few seconds", () async {
      chat.refuseSends = true;
      await expectLater(
        send(_landlord, to: 'student-1'),
        throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.replyNotAccepted)),
      );
    });

    test('a student gets the usual refusal', () async {
      chat.refuseSends = true;
      await expectLater(
        send(studentProfile, to: 'landlord-1'),
        throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.notAccepted)),
      );
    });

    test('the new refusal is translated', () {
      const failure = AppFailure('english', code: FailureCodes.replyNotAccepted);
      for (final locale in AppLocalizations.supportedLocales) {
        final l = lookupAppLocalizations(locale);
        expect(failureText(l, failure), l.failureReplyNotAccepted);
      }
    });
  });

  group("a booking copies the listing as it is stored", () {
    Future<void> book(Property shown) => actions.createBooking(
          me: studentProfile,
          property: shown,
          kind: BookingKind.visit,
          date: '2026-12-01',
          timeSlot: '10:00 AM',
          notes: '',
        );

    test('title, rent and first photo, with the profile phone', () async {
      properties.stored = _stored();
      await book(sampleListing());

      final booking = bookings.created.single;
      expect(booking.propertyTitle, 'Renamed Residence');
      expect(booking.propertyRent, 4100);
      expect(booking.propertyPhoto, 'https://x.test/now.jpg');
      expect(booking.studentPhone, studentProfile.phone);
    });

    test('a listing without photos gives no photo, not a stand-in', () async {
      await book(sampleListing());

      expect(bookings.created.single.propertyPhoto, '');
    });
  });

  test('a listing document never carries the phone number', () {
    final listing = Property.fromMap('p', {...sampleListing().toMap(), 'landlordPhone': '0100000001'});
    // Read from an older listing, but never written back.
    expect(listing.landlordPhone, '0100000001');
    expect(listing.toMap()['landlordPhone'], '');
    expect(listing.toEditableMap()['landlordPhone'], '');
  });
}
