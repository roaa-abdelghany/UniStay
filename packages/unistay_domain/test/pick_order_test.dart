import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// The order the recommender picks listings in must not change when its picking is made faster:
/// these orders were recorded from the implementation before that change
/// (`fixtures/pick_order_golden.json`). Run with `UPDATE_GOLDEN=1` to record them again on purpose.

final _now = DateTime.utc(2026, 12, 13);

Property _listing(int i, int seed) {
  // A small deterministic generator: the same listings on every machine.
  int next(int n) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed % n;
  }

  const areas = ['Dokki', 'Maadi', 'Nasr City', 'Heliopolis', 'Giza Square'];
  const types = PropertyType.values;
  final rent = 1800 + next(40) * 100;
  return Property(
    id: 'p${i.toString().padLeft(3, '0')}',
    title: 'Listing $i',
    address: 'Street $i',
    area: areas[next(areas.length)],
    university: 'Cairo University, Giza',
    distanceKm: 0.3 + next(30) / 10,
    monthlyRent: rent,
    deposit: rent,
    additionalCosts: '',
    type: types[next(types.length)],
    gender: GenderPref.any,
    furnished: next(2) == 0,
    rooms: 1 + next(4),
    availableBeds: 1 + next(3),
    availability: AvailabilityStatus.available,
    featured: false,
    // Few distinct ratings and landlords, so that ties and repeated landlords happen.
    rating: [0.0, 3.5, 4.0, 4.5][next(4)],
    reviewCount: next(20),
    views: next(200),
    favoritesCount: next(30),
    description: '',
    rules: const [],
    amenities: [
      if (next(2) == 0) 'Wi-Fi',
      if (next(3) == 0) 'Parking',
    ],
    photos: const [],
    landlordId: 'l${next(12)}',
    landlordName: 'L',
    landlordPhone: '',
    nearbyServices: const [],
    // About a quarter of the listings are younger than the "new" age at `_now`.
    createdAt: _now.subtract(Duration(days: next(4) == 0 ? next(10) : 30 + next(300))).millisecondsSinceEpoch,
  );
}

UserProfile _user() => UserProfile(
      id: 'u',
      name: 'S',
      email: 's@cu.edu.eg',
      role: UserRole.student,
      university: 'Cairo University, Giza',
      budget: 4200,
      favorites: const ['p003', 'p041'],
      recentlyViewed: const ['p010', 'p020', 'p077'],
      recentSearches: const ['dokki apartment'],
    );

Map<String, List<String>> _orders() {
  final listings = [for (var i = 0; i < 150; i++) _listing(i, 7 + i * 31)];
  List<String> ids(List<AIRecommendation> r) => [for (final x in r) x.propertyId];
  return {
    'all_paged_learning': ids(computeRecommendations(_user(), listings,
        limit: listings.length, page: 3, learned: LearnedWeights.none, now: _now)),
    'all_paged_no_learning': ids(computeRecommendations(_user(), listings, limit: listings.length, page: 3)),
    'top20_unpaged_learning': ids(computeRecommendations(_user(), listings,
        limit: 20, learned: LearnedWeights.none, now: _now)),
    'top5_plain': ids(computeRecommendations(_user(), listings, limit: 5)),
    'all_page5_learning': ids(computeRecommendations(_user(), listings,
        limit: listings.length, page: 5, learned: LearnedWeights.none, now: _now)),
  };
}

void main() {
  final file = File('test/fixtures/pick_order_golden.json');

  test('the picking order is the recorded one', () {
    final now = _orders();
    if (Platform.environment['UPDATE_GOLDEN'] == '1') {
      file.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(now));
    }
    final recorded = (jsonDecode(file.readAsStringSync()) as Map).map(
      (k, v) => MapEntry(k as String, (v as List).cast<String>()),
    );
    expect(now.keys, recorded.keys);
    for (final key in now.keys) {
      expect(now[key], recorded[key], reason: key);
    }
    // The fixture must exercise the picking: many listings, not an empty or tiny list.
    expect(recorded['all_paged_learning']!.length, greaterThan(100));
  });
}
