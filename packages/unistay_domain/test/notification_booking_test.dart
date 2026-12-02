// Which of the two request cards a notification about a booking belongs to.
import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

AppNotification _note({
  NotificationType type = NotificationType.booking,
  String? bookingId = 'b1',
  Map<String, String> args = const {},
}) =>
    AppNotification(
      id: 'n1',
      title: 'Booking update',
      body: '',
      type: type,
      read: false,
      createdAt: 1,
      bookingId: bookingId,
      args: args,
    );

Booking _booking(String id, BookingKind kind) => Booking(
      id: id,
      propertyId: 'p',
      propertyTitle: 'Flat',
      propertyPhoto: '',
      propertyRent: 1,
      studentId: 's',
      studentName: 'Sara',
      studentPhone: '',
      landlordId: 'l',
      kind: kind,
      date: '2026-12-01',
      timeSlot: kind == BookingKind.visit ? '10:00 AM' : Booking.moveInSlot,
      roomOption: '',
      notes: '',
      status: BookingStatus.pending,
      createdAt: 0,
    );

void main() {
  test('the booking decides, whatever the entry says', () {
    final loaded = [_booking('other', BookingKind.booking), _booking('b1', BookingKind.visit)];

    expect(_note(args: {'time': Booking.moveInSlot}).bookingKind(loaded), BookingKind.visit);
    expect(
      _note(type: NotificationType.visit).bookingKind([_booking('b1', BookingKind.booking)]),
      BookingKind.booking,
    );
  });

  group('without the booking', () {
    final others = [_booking('other', BookingKind.visit)];

    test('a visit entry is about a visit', () {
      expect(_note(type: NotificationType.visit).bookingKind(others), BookingKind.visit);
    });

    test('a time of day names a visit', () {
      expect(_note(args: {'time': '01:00 PM'}).bookingKind(others), BookingKind.visit);
    });

    test('a move-in is a booking request', () {
      expect(_note(args: {'time': Booking.moveInSlot}).bookingKind(others), BookingKind.booking);
    });

    test('an entry that tells neither opens the booking requests', () {
      expect(_note().bookingKind(const []), BookingKind.booking);
      expect(_note(args: {'time': ''}).bookingKind(const []), BookingKind.booking);
    });
  });
}
