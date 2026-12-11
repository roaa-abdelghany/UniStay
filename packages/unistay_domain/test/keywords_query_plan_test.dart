import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _p(String id,
        {String title = 'Prop',
        String area = 'Area',
        String address = 'Street',
        String uni = '6th of October University',
        PropertyType type = PropertyType.apartment,
        int rent = 3000,
        double km = 1,
        bool featured = false,
        double? lat,
        double? lng}) =>
    Property(
      id: id,
      title: title,
      address: address,
      area: area,
      university: uni,
      distanceKm: km,
      monthlyRent: rent,
      deposit: rent,
      additionalCosts: '',
      type: type,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: featured,
      rating: 4.5,
      reviewCount: 1,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: const ['Wi-Fi'],
      photos: const [],
      lat: lat,
      lng: lng,
      landlordId: 'l',
      landlordName: 'L',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

void main() {
  group('tokenize', () {
    test('splits on non-letters and lowercases, Arabic included', () {
      expect(tokenize('Sunrise, Al-Hosary (6th)!'), ['sunrise', 'al', 'hosary', '6th']);
      expect(tokenize('شقة مريحة، المهندسين'), ['شقة', 'مريحة', 'المهندسين']);
      expect(tokenize('   '), isEmpty);
    });
  });

  group('Property.keywordsFor', () {
    test('contains each token and its prefixes of length 2..10, unique', () {
      final k = Property.keywordsFor(
        title: 'Sunrise Residence',
        area: 'Al-Hosary',
        address: 'Al-Hosary District',
        university: '6th of October University',
        typeLabel: 'Private Room',
      );
      expect(k, containsAll(['sunrise', 'su', 'sun', 'sunris', 'residence', 'reside', 'hosary']));
      expect(k, isNot(contains('s')), reason: 'single letters are not prefixes');
      final long = Property.keywordsFor(title: 'Abcdefghijklmnop', area: '', address: '', university: '', typeLabel: '');
      expect(long, containsAll(['abcdefghij', 'abcdefghijklmnop']));
      expect(long, isNot(contains('abcdefghijk')), reason: 'prefixes stop at ten characters');
      expect(k.toSet().length, k.length, reason: 'unique');
      expect(k.length, lessThanOrEqualTo(200));
    });

    test('supports Arabic tokens by prefix', () {
      final k = Property.keywordsFor(
        title: 'شقة مريحة',
        area: 'المهندسين',
        address: '',
        university: 'Cairo University, Giza',
        typeLabel: 'Bed',
      );
      expect(k, containsAll(['شقة', 'شق', 'مريحة', 'مر', 'المهندسين', 'ال', 'المهن']));
    });

    test('never returns more than 200 entries', () {
      final long = List.generate(300, (i) => 'word$i').join(' ');
      final k = Property.keywordsFor(
        title: long,
        area: long,
        address: long,
        university: long,
        typeLabel: long,
      );
      expect(k.length, 200);
    });

    test('Property.toMap writes keywords and lat/lng only when present', () {
      final withGeo = _p('a', title: 'Sunrise', lat: 29.97, lng: 30.95).toMap();
      expect(withGeo['lat'], 29.97);
      expect(withGeo['lng'], 30.95);
      expect(withGeo['keywords'], contains('sunrise'));
      expect(withGeo.containsKey('mapX'), isFalse);

      final legacy = _p('b').toMap();
      expect(legacy.containsKey('lat'), isFalse);
      expect(legacy.containsKey('lng'), isFalse);
      expect(legacy['keywords'], isA<List<String>>());
    });

    test('Property.fromMap reads lat/lng and ignores wrong types', () {
      final p = Property.fromMap('x', {'lat': 29.97, 'lng': '30.9'});
      expect(p.lat, 29.97);
      expect(p.lng, isNull);
    });
  });

  group('Property.distanceFor', () {
    test('is zero at the campus and one decimal elsewhere', () {
      expect(Property.distanceFor('6th of October University', 29.9770, 30.9480), 0);
      final d = Property.distanceFor('6th of October University', 29.9770, 30.9580);
      expect(d, isNotNull);
      expect((d! * 10).roundToDouble(), d * 10, reason: 'one decimal place');
      expect(d, closeTo(0.9, 0.2));
    });

    test('is null without coordinates or for an unknown university', () {
      expect(Property.distanceFor('6th of October University', null, 30.9), isNull);
      expect(Property.distanceFor('6th of October University', 29.9, null), isNull);
      expect(Property.distanceFor('Nowhere', 29.9, 30.9), isNull);
    });
  });

  group('planQuery', () {
    test('default filters order by featured then newest, with no server restrictions', () {
      final plan = planQuery(FilterState.defaults, '');
      expect(plan.university, isNull);
      expect(plan.type, isNull);
      expect(plan.keyword, isNull);
      expect(plan.minRent, isNull);
      expect(plan.maxRent, isNull);
      expect(plan.orderBy, [
        (field: 'featured', descending: true),
        (field: 'createdAt', descending: true),
      ]);
    });

    test('sends university and type equality to the server', () {
      final plan = planQuery(
        FilterState.defaults.copyWith(university: 'Ain Shams University', type: PropertyType.bed),
        '',
      );
      expect(plan.university, 'Ain Shams University');
      expect(plan.type, PropertyType.bed);
    });

    test('rent range goes to the server only when sorting by price', () {
      final byPrice = planQuery(
        FilterState.defaults.copyWith(minRent: 2000, maxRent: 5000, sortBy: SortBy.priceAsc),
        '',
      );
      expect(byPrice.minRent, 2000);
      expect(byPrice.maxRent, 5000);
      expect(byPrice.orderBy, [(field: 'monthlyRent', descending: false)]);

      final byRecommended = planQuery(
        FilterState.defaults.copyWith(minRent: 2000, maxRent: 5000),
        '',
      );
      expect(byRecommended.minRent, isNull);
      expect(byRecommended.maxRent, isNull);
    });

    test('a maximum at the slider top means no cap', () {
      final plan = planQuery(
        FilterState.defaults.copyWith(maxRent: FilterState.rentSliderMax, sortBy: SortBy.priceDesc),
        '',
      );
      expect(plan.maxRent, isNull);
      expect(plan.orderBy, [(field: 'monthlyRent', descending: true)]);
    });

    test('maps the other sorts to their server keys', () {
      expect(planQuery(FilterState.defaults.copyWith(sortBy: SortBy.distance), '').orderBy,
          [(field: 'distanceKm', descending: false)]);
      expect(planQuery(FilterState.defaults.copyWith(sortBy: SortBy.rating), '').orderBy,
          [(field: 'rating', descending: true)]);
      expect(planQuery(FilterState.defaults.copyWith(sortBy: SortBy.newest), '').orderBy,
          [(field: 'createdAt', descending: true)]);
    });

    test('keyword is the longest search token, lowercased and cut to ten characters', () {
      expect(planQuery(FilterState.defaults, 'Apartment Sun').keyword, 'apartment');
      expect(planQuery(FilterState.defaults, 'Extraordinarylongword').keyword, 'extraordin');
      expect(planQuery(FilterState.defaults, '   ').keyword, isNull);
      // Sent in the spelling keywords are stored in (ta marbuta as ha).
      expect(planQuery(FilterState.defaults, 'شقة مريحة').keyword, 'مريحه');
    });

    test('the All option sends no university filter', () {
      expect(planQuery(FilterState.defaults, '').university, isNull);
    });
  });

  group('one spelling for listings and searches', () {
    List<String> found(List<Property> list, String search, [FilterState filters = FilterState.defaults]) =>
        [for (final p in queryProperties(list, search: search, filters: filters)) p.id];

    /// The server's part of a search over the keywords [stored] on a listing.
    bool serverFinds(Iterable<String> stored, String search) =>
        planQuery(FilterState.defaults, search).keywords.any(stored.toSet().contains);

    /// Keywords as listings saved before this release hold them: words as typed, and prefixes.
    Set<String> oldKeywords(Property p) => {
          for (final text in [p.title, p.area, p.address, p.university, p.type.label])
            for (final word in tokenize(text)) ...[
              word,
              for (var k = 2; k <= word.length && k <= 10; k++) word.substring(0, k),
            ],
        };

    final arabic = _p('a', title: 'شقة الأندلس', area: 'المهندسين', address: 'شارع ٦ أكتوبر، الدقى');

    test('a listing is found however its words are spelled', () {
      // Another spelling, with or without the article, or only begun.
      for (final search in [
        'الأندلس', 'الاندلس', 'اندلس', 'أندلس', 'الأَنْدَلُس', 'شقه', 'شقة', 'مهندسين', 'المهندسين',
        'المهن', 'مهن', 'الم', 'دقي', 'الدقي', 'الدقى', '6', '٦', 'اكتوبر',
      ]) {
        expect(found([arabic], search), ['a'], reason: 'on the device: $search');
        expect(serverFinds(arabic.keywords, search), isTrue, reason: 'on the server: $search');
      }
    });

    test('a listing saved before keeps every search that found it', () {
      final old = oldKeywords(arabic);
      for (final word in ['شقة', 'الأندلس', 'المهندسين', 'المهن', 'الم', 'الدقى', 'أكتوبر', '٦', 'شارع']) {
        // The earlier app asked for the typed word itself.
        expect(old, contains(word), reason: 'found before: $word');
        expect(serverFinds(old, word), isTrue, reason: 'still on the server: $word');
        expect(found([arabic], word), ['a'], reason: 'still on the device: $word');
      }
      // Typed without the article against words stored with it.
      for (final search in ['دقى', 'مهندسين', 'أندلس']) {
        expect(serverFinds(old, search), isTrue, reason: search);
      }
    });

    test('apps that search as typed still find a listing saved now', () {
      for (final word in tokenize('شقة الأندلس المهندسين ٦ أكتوبر الدقى')) {
        expect(arabic.keywords, contains(word));
      }
    });

    test('whole words are kept when the list is cut', () {
      final long = Property.keywordsFor(
        title: List.generate(30, (i) => '${i}abcdefghij').join(' '),
        area: '',
        address: '',
        university: 'Ain Shams University',
        typeLabel: 'Bed',
      );
      expect(long.length, 200);
      expect(long, containsAll(['29abcdefghij', 'ain', 'shams', 'university', 'bed']));
    });

    test('an Arabic word is asked for as stored now and as stored before', () {
      expect(planQuery(FilterState.defaults, 'الأندلس').keywords, ['اندلس', 'الأندلس', 'الاندلس', 'أندلس']);
    });

    test('an English search asks for one spelling', () {
      expect(planQuery(FilterState.defaults, 'Sunrise').keywords, ['sunrise']);
    });

    test('filler words are not required', () {
      final flat = _p('a', title: 'Nile Flat', uni: 'MSA University, October');
      expect(found([flat], 'flat near MSA'), ['a']);
      expect(found([flat], 'a flat with the Nile, please'), ['a']);
      expect(found([flat], 'عايز flat قريب من MSA'), ['a']);
      expect(found([flat], 'garden flat near MSA'), isEmpty);
      expect(planQuery(FilterState.defaults, 'looking for a flat').keywords, ['flat']);
    });

    test('a search of filler words only still asks for them', () {
      final list = [_p('a', title: 'The Place'), _p('b', title: 'Other')];
      expect(found(list, 'place'), ['a']);
      expect(planQuery(FilterState.defaults, 'near').keywords, ['near']);
    });

    test('the nearby filter keeps listings that name that kind of service', () {
      Property near(String id, List<NearbyServiceType> types) => Property.fromMap(id, {
            ..._p(id).toMap(),
            'nearbyServices': [
              for (final t in types) {'name': 'x', 'type': t.value, 'distance': '100 m'},
            ],
          });
      final list = [
        near('metro', [NearbyServiceType.transport, NearbyServiceType.pharmacy]),
        near('shop', [NearbyServiceType.supermarket]),
        near('none', []),
      ];
      expect(found(list, '', const FilterState(near: NearbyServiceType.pharmacy)), ['metro']);
      expect(found(list, '', const FilterState(near: NearbyServiceType.supermarket)), ['shop']);
      expect(found(list, ''), ['metro', 'shop', 'none']);
      // The server is not asked about it: the query is the same, and paging reads on.
      expect(planQuery(const FilterState(near: NearbyServiceType.pharmacy), '').keywords, isEmpty);
    });
  });

  group('queryProperties search', () {
    test('requires every search token to appear, in any order', () {
      final list = [
        _p('a', title: 'Sunrise Residence', area: 'Al-Hosary'),
        _p('b', title: 'Sunrise Studio', area: 'Nasr City'),
        _p('c', title: 'Garden Flat', area: 'Al-Hosary'),
      ];
      final res = queryProperties(list, search: 'hosary sunrise');
      expect(res.map((p) => p.id), ['a']);
    });

    test('equal sort keys keep the incoming server order', () {
      final res = queryProperties(
        [_p('b', rent: 2000), _p('a', rent: 2000), _p('c', rent: 1000)],
        filters: FilterState.defaults.copyWith(sortBy: SortBy.priceAsc),
      );
      expect(res.map((p) => p.id), ['c', 'b', 'a']);
    });
  });
}
