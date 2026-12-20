import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _listing({String? availableFrom, AvailabilityStatus availability = AvailabilityStatus.available}) =>
    Property.fromMap('p', {
      'title': 'Room',
      'availability': availability.label,
      'availableBeds': availability == AvailabilityStatus.fullyBooked ? 0 : 2,
      'availableFrom': availableFrom,
    });

void main() {
  test('a listing with no day is open unless it is fully booked', () {
    expect(_listing().isAvailableOn('2027-09-01'), isTrue);
    expect(_listing(availability: AvailabilityStatus.fullyBooked).isAvailableOn('2027-09-01'), isFalse);
  });

  test('a listing with a day is open from that day on, even when fully booked today', () {
    final full = _listing(availableFrom: '2027-09-01', availability: AvailabilityStatus.fullyBooked);
    expect(full.isAvailableOn('2027-08-31'), isFalse);
    expect(full.isAvailableOn('2027-09-01'), isTrue);
    expect(full.isAvailableOn('2028-01-01'), isTrue);
  });

  test('the day is read and written, and a bad stored day reads as none', () {
    expect(_listing(availableFrom: '2027-09-01').toMap()['availableFrom'], '2027-09-01');
    expect(_listing().toMap()['availableFrom'], isNull);
    expect(_listing(availableFrom: '2027-13-01').availableFrom, isNull);
    expect(Property.isCalendarDay('2028-02-29'), isTrue);
    expect(Property.isCalendarDay('2027-02-29'), isFalse);
  });

  test('the move-in filter keeps only listings open on that day', () {
    final soon = _listing(availableFrom: '2027-09-01');
    final later = Property.fromMap('q', {..._listing(availableFrom: '2028-02-01').toMap()});
    final found = queryProperties([soon, later], filters: const FilterState(moveIn: '2027-10-01'));
    expect(found.map((p) => p.id), ['p']);
    expect(queryProperties([soon, later]).length, 2);
  });
}
