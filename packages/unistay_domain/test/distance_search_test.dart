// Distances to any campus, walking time, the filters and chips that use them, and what the
// recommendations make of a missing budget and of "Not interested".
import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _msa = 'MSA University, October';
const _october = '6th of October University';
const _cairo = 'Cairo University, Giza';

/// A listing [north] km north of [near]'s campus, listed for [university]. Without [pin] it has no
/// position.
Property _p(
  String id, {
  String university = _october,
  String near = _msa,
  double north = 0.5,
  double? km,
  bool pin = true,
  int rent = 3000,
}) {
  final campus = Catalog.locationOf(near)!;
  final lat = pin ? campus.lat + north / 111.19 : null;
  final lng = pin ? campus.lng : null;
  return Property(
    id: id,
    title: id,
    address: 'x',
    area: 'x',
    university: university,
    distanceKm: km ?? Property.distanceFor(university, lat, lng) ?? 1,
    monthlyRent: rent,
    deposit: rent,
    additionalCosts: '',
    type: PropertyType.apartment,
    gender: GenderPref.any,
    furnished: true,
    rooms: 2,
    availableBeds: 1,
    availability: AvailabilityStatus.available,
    featured: false,
    rating: 0,
    reviewCount: 0,
    views: 0,
    favoritesCount: 0,
    description: '',
    rules: const [],
    amenities: const [],
    photos: const [],
    lat: lat,
    lng: lng,
    landlordId: 'l-$id',
    landlordName: 'L',
    landlordPhone: '',
    nearbyServices: const [],
    createdAt: 0,
  );
}

UserProfile _student({int budget = 4000, String university = _msa}) => UserProfile(
    id: 's', name: 'S', email: 's@example.com', role: UserRole.student, university: university, budget: budget);

List<String> _ids(List<Property> list) => [for (final p in list) p.id];

void main() {
  group('walking time', () {
    test('assumes 4.8 km/h over a way 1.3 times the straight line', () {
      expect(walkingMinutes(4.8 / 1.3), 60);
      expect(walkingMinutes(0), 1);
      expect(kmWithinWalk(60), closeTo(4.8 / 1.3, 1e-9));
    });

    test('is shown beside a distance only up to an hour', () {
      expect(shownWalkingMinutes(0.4), 7);
      expect(shownWalkingMinutes(4.8 / 1.3), walkingShownMaxMinutes);
      expect(shownWalkingMinutes(3.8), isNull);
      expect(shownWalkingMinutes(25.4), isNull);
      // The search by walking time goes further than what is shown.
      expect(walkingMinutes(25.4), 413);
      expect(const FilterState(maxWalkMinutes: 120).distanceLimitKm, greaterThan(7));
    });

    test('the limit read from a walking time holds every distance shown within it', () {
      for (var minutes = 1; minutes <= FilterState.walkMinutesMax; minutes++) {
        final limit = FilterState(maxWalkMinutes: minutes).distanceLimitKm!;
        for (var tenths = 0; tenths <= 150; tenths++) {
          final km = tenths / 10;
          if (walkingMinutes(km) <= minutes) expect(km, lessThanOrEqualTo(limit), reason: '$minutes min, $km km');
        }
      }
    });
  });

  group('distance to any campus', () {
    test('is the stored one for the listing\'s own campus, and measured from the pin for another', () {
      final p = _p('a', km: 9.9);
      expect(p.distanceTo(_october), 9.9);
      expect(p.distanceTo(_msa), 0.5);
      expect(p.distanceTo('Elsewhere'), isNull);
      expect(_p('b', pin: false).distanceTo(_msa), isNull);
      expect(_p('c', university: _msa, pin: false, km: 2).distanceTo(_msa), 2);
    });

    // Attached to another campus but next to MSA; MSA's own but far; attached to Cairo and far;
    // another's without a pin, whose stored distance says nothing about MSA.
    final listings = [
      _p('own-far', university: _msa, north: 3),
      _p('other-near', north: 0.4),
      _p('cairo-far', university: _cairo, near: _cairo, north: 0.1),
      _p('no-pin', pin: false, km: 0.1),
    ];

    test('"within N km of" a campus counts listings of every university', () {
      const filters = FilterState(distanceFrom: _msa, maxDistance: 1);
      expect(_ids(queryProperties(listings, filters: filters)), ['other-near']);
    });

    test('a walking time counts the same way', () {
      expect(_ids(queryProperties(listings, filters: const FilterState(distanceFrom: _msa, maxWalkMinutes: 10))),
          ['other-near']);
      expect(_ids(queryProperties(listings, filters: const FilterState(distanceFrom: _msa, maxWalkMinutes: 5))),
          isEmpty);
      // Without a campus, each from its own.
      expect(_ids(queryProperties(listings, filters: const FilterState(maxWalkMinutes: 5))),
          ['cairo-far', 'no-pin']);
    });

    test('nearest first compares distances to one campus; the unknown come last', () {
      const filters = FilterState(distanceFrom: _msa, sortBy: SortBy.distance);
      expect(_ids(queryProperties(listings, filters: filters)), ['other-near', 'own-far', 'cairo-far', 'no-pin']);
    });

    test('the university filter still means the listings listed for it', () {
      expect(_ids(queryProperties(listings, filters: const FilterState(university: _msa))), ['own-far']);
    });

    test('a nearest-first order over every university is measured from the student\'s campus', () {
      const sorted = FilterState(sortBy: SortBy.distance);
      expect(sorted.measuredFrom(_msa).distanceFrom, _msa);
      expect(sorted.measuredFrom(null).distanceFrom, isNull);
      expect(sorted.measuredFrom('Elsewhere').distanceFrom, isNull);
      expect(sorted.copyWith(university: _cairo).measuredFrom(_msa).distanceFrom, isNull);
      expect(sorted.copyWith(distanceFrom: _cairo).measuredFrom(_msa).distanceFrom, _cairo);
      expect(const FilterState().measuredFrom(_msa).distanceFrom, isNull);
    });

    test('listings are read around a campus only when the server cannot answer', () {
      expect(planAround(const FilterState()), isNull);
      expect(planAround(const FilterState(maxDistance: 2)), isNull);
      expect(planAround(const FilterState(distanceFrom: _msa)), isNull);
      expect(planAround(const FilterState(distanceFrom: _msa, university: _msa, maxDistance: 2)), isNull);
      expect(planAround(const FilterState(distanceFrom: _msa, maxDistance: 2)), (campus: _msa, maxKm: 2.0));
      expect(planAround(const FilterState(distanceFrom: _msa, sortBy: SortBy.distance)),
          (campus: _msa, maxKm: null));
      final walk = planAround(const FilterState(distanceFrom: _msa, maxWalkMinutes: 10))!;
      expect(walk.maxKm, closeTo(kmWithinWalk(10.5), 1e-9));
    });

    test('the campus and the walking time are kept with the filters; unusable ones are dropped', () {
      const filters = FilterState(distanceFrom: _msa, maxWalkMinutes: 15);
      final kept = FilterState.fromMap(filters.toMap());
      expect((kept.distanceFrom, kept.maxWalkMinutes), (_msa, 15));
      final bad = FilterState.fromMap({'distanceFrom': 'Elsewhere', 'maxWalkMinutes': 'soon'});
      expect((bad.distanceFrom, bad.maxWalkMinutes), (null, null));
    });
  });

  group('chips', () {
    test('there is one for every filter in place, and none for the defaults or the order', () {
      expect(activeFilterChips(const FilterState(sortBy: SortBy.newest)), isEmpty);
      const all = FilterState(
        university: _msa,
        distanceFrom: _cairo,
        maxDistance: 2,
        maxWalkMinutes: 30,
        type: PropertyType.bed,
        gender: GenderPref.female,
        amenities: ['Wi-Fi', 'Parking'],
        furnished: FurnishedFilter.furnished,
        minRooms: 2,
        near: NearbyServiceType.pharmacy,
        maxRent: 4000,
      );
      final chips = activeFilterChips(all);
      expect({for (final c in chips) c.kind}, {
        SearchChipKind.university,
        SearchChipKind.walk,
        SearchChipKind.distance,
        SearchChipKind.type,
        SearchChipKind.gender,
        SearchChipKind.amenity,
        SearchChipKind.furnished,
        SearchChipKind.rooms,
        SearchChipKind.near,
        SearchChipKind.price,
      });
      // Removing them one by one leaves nothing.
      var f = all;
      for (final chip in chips) {
        f = dropUnusedCampus(f, revertSearchChip(f, FilterState.defaults, chip));
      }
      expect(f.toMap(), FilterState.defaults.toMap());
    });

    test('a campus without a limit has a chip of its own', () {
      expect(activeFilterChips(const FilterState(distanceFrom: _msa)), const [SearchChip(SearchChipKind.campus)]);
    });

    test('a walk "from" a university measures from it, whichever university a listing is for', () {
      const base = FilterState(university: _cairo);
      final r = applyParsedSearch(parseSearch('flat 10 minutes walk from MSA'), base);
      expect(r.filters.distanceFrom, _msa);
      expect(r.filters.university, Catalog.allUniversities);
      expect(r.filters.maxWalkMinutes, 10);
      expect(r.chips, const [SearchChip(SearchChipKind.walkFrom), SearchChip(SearchChipKind.type)]);

      final back = removeSearchChip(r.filters, base, r.chips.first);
      expect((back.university, back.distanceFrom, back.maxWalkMinutes), (_cairo, null, null));
    });

    test('naming a university drops a campus chosen for distances, which removing the chip restores', () {
      const base = FilterState(distanceFrom: _msa, sortBy: SortBy.distance);
      final r = applyParsedSearch(parseSearch('flat near Cairo University'), base);
      expect((r.filters.university, r.filters.distanceFrom), (_cairo, null));

      final back = removeSearchChip(r.filters, base, const SearchChip(SearchChipKind.university));
      expect((back.university, back.distanceFrom), (Catalog.allUniversities, _msa));
    });

    test('a walk without a university only bounds the time', () {
      const base = FilterState(university: _cairo);
      final r = applyParsedSearch(parseSearch('10 min walk'), base);
      expect((r.filters.university, r.filters.distanceFrom, r.filters.maxWalkMinutes), (_cairo, null, 10));
      expect(r.chips, const [SearchChip(SearchChipKind.walk)]);
      expect(r.chips.single.sameFilter(const SearchChip(SearchChipKind.walkFrom)), isTrue);
    });
  });

  group('recommendations', () {
    test('never include what the student is not interested in', () {
      final recs = computeRecommendations(_student(), [_p('a'), _p('b')], notInterested: {'a'});
      expect([for (final r in recs) r.propertyId], ['b']);
    });

    test('without a budget, say nothing about one and do not rank by rent', () {
      final listings = [_p('dear', rent: 20000, north: 0.2), _p('cheap', rent: 1000, north: 0.9)];
      final recs = computeRecommendations(_student(budget: UserProfile.noBudget), listings);
      expect(recs.first.propertyId, 'dear', reason: 'the nearer one, whatever it costs');
      expect([for (final r in recs) ...r.reasons.map((x) => x.kind)],
          isNot(contains(RecommendationReasonKind.budget)));
      expect(computeRecommendations(_student(), listings).first.propertyId, 'cheap');
    });

    test('a listing of another university near the campus counts as near it', () {
      final rec = computeRecommendations(_student(), [_p('other', north: 0.4)]).single;
      final near = rec.reasons.singleWhere((r) => r.kind == RecommendationReasonKind.nearCampus);
      expect(near.km, '0.4');
    });
  });

  test('a typed budget is read in either digits, left out, or refused', () {
    expect(UserProfile.parseBudget(''), UserProfile.noBudget);
    expect(UserProfile.parseBudget('  '), UserProfile.noBudget);
    expect(UserProfile.parseBudget('3500'), 3500);
    expect(UserProfile.parseBudget('3,500'), 3500);
    expect(UserProfile.parseBudget('٣٥٠٠'), 3500);
    for (final bad in ['999', '25001', 'abc', '0', '-2000', '3.5']) {
      expect(UserProfile.parseBudget(bad), isNull, reason: bad);
    }
  });
}
