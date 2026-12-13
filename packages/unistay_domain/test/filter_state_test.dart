import 'dart:convert';

import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Through JSON, as the device keeps it.
FilterState _kept(Map<String, Object?> map) =>
    FilterState.fromMap(jsonDecode(jsonEncode(map)) as Map<String, dynamic>);

void main() {
  test('every filter and the sort order survive being saved', () {
    const filters = FilterState(
      university: 'Ain Shams University',
      minRent: 2000,
      maxRent: 6000,
      type: PropertyType.bed,
      gender: GenderPref.female,
      furnished: FurnishedFilter.furnished,
      minRooms: 3,
      maxDistance: 2.5,
      amenities: ['Parking', 'Wi-Fi'],
      near: NearbyServiceType.supermarket,
      sortBy: SortBy.priceDesc,
    );

    expect(_kept(filters.toMap()).toMap(), filters.toMap());
    expect(_kept(FilterState.defaults.toMap()).toMap(), FilterState.defaults.toMap());
  });

  test('the move-in day survives being saved, can be cleared, and a bad day reads as none', () {
    const filters = FilterState(moveIn: '2027-09-15');
    expect(_kept(filters.toMap()).moveIn, '2027-09-15');
    expect(filters.copyWith(clearMoveIn: true).moveIn, isNull);
    expect(_kept({'moveIn': '2027-02-31'}).moveIn, isNull);
    expect(_kept({'moveIn': 'soon'}).moveIn, isNull);
  });

  test('the nearby filter can be cleared', () {
    const filters = FilterState(near: NearbyServiceType.transport);
    expect(filters.copyWith().near, NearbyServiceType.transport);
    expect(filters.copyWith(clearNear: true).near, isNull);
    expect(_kept(filters.toMap()).near, NearbyServiceType.transport);
  });

  test('nothing saved reads as the defaults', () {
    expect(_kept(const {}).toMap(), FilterState.defaults.toMap());
  });

  test('a value that is unknown or of the wrong kind reads as the default', () {
    final filters = _kept(const {
      'university': 'A University That Closed',
      'minRent': 'cheap',
      'maxRent': null,
      'type': 'Castle',
      'gender': 3,
      'furnished': 'Half',
      'minRooms': 1.5,
      'maxDistance': 'near',
      'amenities': 'Wi-Fi',
      'near': 'beach',
      'sortBy': 'random',
    });

    expect(filters.toMap(), FilterState.defaults.toMap());
  });

  test('numbers are brought within what the controls show, and unknown amenities dropped', () {
    final filters = _kept(const {
      'minRent': 90000,
      'maxRent': 10,
      'minRooms': 9,
      'maxDistance': 500,
      'amenities': ['Moat', 'Wi-Fi', 7],
    });

    expect(filters.maxRent, FilterState.rentSliderMin);
    expect(filters.minRent, FilterState.rentSliderMin);
    expect(filters.minRooms, 4);
    expect(filters.maxDistance, FilterState.distanceSliderMax);
    expect(filters.amenities, ['Wi-Fi']);
  });
}
