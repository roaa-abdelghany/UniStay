import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Booking _booking({String reason = '', String note = ''}) => Booking(
      id: 'b1',
      propertyId: 'p1',
      propertyTitle: 'Flat',
      propertyPhoto: '',
      propertyRent: 3000,
      studentId: 's1',
      studentName: 'Sara',
      studentPhone: '',
      landlordId: 'l1',
      kind: BookingKind.visit,
      date: '2030-01-10',
      timeSlot: '10:00 AM',
      roomOption: '',
      notes: '',
      status: BookingStatus.rejected,
      createdAt: 1,
      rejectReason: reason,
      rejectNote: note,
    );

void main() {
  test('a new request is written without a reason, so the create rules still accept it', () {
    final map = _booking().toMap();
    expect(map.containsKey('rejectReason'), isFalse);
    expect(map.containsKey('rejectNote'), isFalse);
  });

  test('a reason and note survive a round trip', () {
    final back = Booking.fromMap('b1', _booking(reason: 'date', note: 'Try the 20th').toMap());
    expect(back.rejectReason, 'date');
    expect(back.rejectNote, 'Try the 20th');
  });

  test('an unknown stored reason reads as none', () {
    final map = _booking(reason: 'date').toMap()..['rejectReason'] = 'rude';
    expect(Booking.fromMap('b1', map).rejectReason, '');
  });

  test('the reasons are the three the rules accept', () {
    expect(Booking.rejectReasons, ['full', 'date', 'other']);
    expect(Booking.rejectNoteMax, 300);
  });
}
