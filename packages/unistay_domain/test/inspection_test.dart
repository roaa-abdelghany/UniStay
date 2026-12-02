import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _mark = {'date': '2026-11-20', 'note': 'Visited.', 'at': 1000};

Map<String, dynamic> _stored({Object? inspection = _mark}) => {
      'title': 'Flat',
      'address': '1 St',
      'university': 'Cairo University, Giza',
      'lat': 30.03,
      'lng': 31.21,
      'landlordId': 'll1',
      if (inspection != null) 'inspection': inspection,
    };

void main() {
  test('a stored mark is read with its day, note and time', () {
    final mark = Property.fromMap('p', _stored()).inspection!;
    expect((mark.date, mark.note, mark.at), ('2026-11-20', 'Visited.', 1000));
    expect(mark.toMap(), _mark);
  });

  test('without a day there is no mark, whatever else is stored', () {
    for (final bad in <Object?>[
      null,
      true,
      'yes',
      <Object?>[],
      <String, Object?>{},
      {'note': 'Visited.'},
      {'date': 20261120},
      {'date': '20/11/2026', 'note': 'Visited.'},
    ]) {
      expect(Property.fromMap('p', _stored(inspection: bad)).inspection, isNull, reason: '$bad');
    }
    // A wrongly typed note or time is left out rather than shown.
    final mark = Inspection.fromValue({'date': '2026-11-20', 'note': 5, 'at': 'now'})!;
    expect((mark.note, mark.at), ('', 0));
  });

  test('no listing write carries the mark: only an administrator writes it', () {
    final listing = Property.fromMap('p', _stored());
    expect(listing.toMap().containsKey('inspection'), isFalse);
    expect(listing.toEditableMap().containsKey('inspection'), isFalse);
    expect(listing.toEditableMap(keepBeds: true).containsKey('inspection'), isFalse);
    expect(Property.serverManagedKeys, contains('inspection'));
  });

  test('a copy keeps the mark unless told otherwise', () {
    final listing = Property.fromMap('p', _stored());
    expect(listing.copyWith(views: 3).inspection, same(listing.inspection));
    expect(listing.copyWith(inspection: () => null).inspection, isNull);
    const later = Inspection(date: '2026-11-25', note: 'Again.', at: 2000);
    expect(listing.copyWith(inspection: () => later).inspection, same(later));
  });

  test('the title, address, university and pin say whether it is the same place', () {
    final seen = Property.fromMap('p', _stored());
    bool same(Map<String, dynamic> change) => seen.isSamePlaceAs(Property.fromMap('p', {..._stored(), ...change}));

    expect(same({}), isTrue);
    expect(same({'monthlyRent': 9000, 'description': 'New', 'area': 'Elsewhere', 'views': 4}), isTrue);
    for (final change in <Map<String, dynamic>>[
      {'title': 'Another'},
      {'address': '2 St'},
      {'university': 'Ain Shams University'},
      {'lat': 30.04},
      {'lng': 31.3},
      {'lat': null, 'lng': null},
    ]) {
      expect(same(change), isFalse, reason: '$change');
    }
  });

  test('the latest day of a mark is today as the rules count it, two hours ahead of UTC', () {
    expect(Inspection.latestDay(DateTime.utc(2026, 11, 20, 21, 59)), DateTime(2026, 11, 20));
    expect(Inspection.latestDay(DateTime.utc(2026, 11, 20, 22)), DateTime(2026, 11, 21));
    expect(Inspection.latestDay(DateTime.utc(2026, 12, 31, 23)), DateTime(2027, 1, 1));
  });

  test('both administrator actions are stored by value and read back', () {
    for (final (action, value) in [
      (AdminAction.listingInspected, 'listing_inspected'),
      (AdminAction.listingInspectionRemoved, 'listing_inspection_removed'),
    ]) {
      expect(action.value, value);
      // The rules limit the stored action to 40 characters.
      expect(action.value.length, lessThanOrEqualTo(40));
      expect(AdminAction.fromValue(value), action);
    }
  });

  test('an assistant card reads the day it was inspected', () {
    AssistantListing card(Object? day) => AssistantListing.fromMap({'id': 'a', 'inspectedOn': day});
    expect(card('2026-11-20').inspection!.date, '2026-11-20');
    expect(card('').inspection, isNull);
    expect(card(null).inspection, isNull);
  });
}
