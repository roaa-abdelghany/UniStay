import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Booking _b(String id, String date, String slot,
        {BookingStatus status = BookingStatus.accepted, BookingKind kind = BookingKind.visit}) =>
    Booking(
      id: id,
      propertyId: 'p',
      propertyTitle: 'Flat',
      propertyPhoto: '',
      propertyRent: 1,
      studentId: 's',
      studentName: 'S',
      studentPhone: '',
      landlordId: 'l',
      kind: kind,
      date: date,
      timeSlot: slot,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 0,
    );

void main() {
  test('only accepted requests from today to a week ahead, grouped by day and ordered by time', () {
    final agenda = agendaFor([
      _b('late', '2030-03-09', '10:00 AM'), // 8 days ahead: outside
      _b('edge', '2030-03-08', '10:00 AM'), // 7 days ahead: in
      _b('past', '2030-02-28', '10:00 AM'),
      _b('pending', '2030-03-01', '10:00 AM', status: BookingStatus.pending),
      _b('rejected', '2030-03-01', '10:00 AM', status: BookingStatus.rejected),
      _b('pm', '2030-03-01', '03:00 PM'),
      _b('am', '2030-03-01', '09:30 AM'),
      _b('noon', '2030-03-01', '12:00 PM'),
      _b('move', '2030-03-01', Booking.moveInSlot, kind: BookingKind.booking),
      _b('tomorrow', '2030-03-02', '11:00 AM'),
    ], today: '2030-03-01');

    expect([for (final d in agenda) d.date], ['2030-03-01', '2030-03-02', '2030-03-08']);
    expect([for (final b in agenda.first.items) b.id], ['move', 'am', 'noon', 'pm']);
  });

  test('a week ahead crosses a month and a leap day', () {
    expect(agendaFor([_b('a', '2028-03-01', '10:00 AM')], today: '2028-02-23'), hasLength(1));
    expect(agendaFor([_b('a', '2028-03-02', '10:00 AM')], today: '2028-02-23'), isEmpty);
  });

  test('nothing for a day that is not one, and nothing when there are no requests', () {
    expect(agendaFor([_b('a', '2030-03-01', '10:00 AM')], today: 'soon'), isEmpty);
    expect(agendaFor([_b('a', '2030-03-01', '10:00 AM')], today: '2030-02-30'), isEmpty);
    expect(agendaFor(const [], today: '2030-03-01'), isEmpty);
  });

  test('slotMinutes reads hours, noon and midnight; the move-in first and the unreadable last', () {
    expect(slotMinutes('12:00 AM'), 0);
    expect(slotMinutes('12:30 PM'), 12 * 60 + 30);
    expect(slotMinutes('07:00 PM'), 19 * 60);
    expect(slotMinutes(Booking.moveInSlot), -1);
    expect(slotMinutes('whenever'), 24 * 60);
  });
}
