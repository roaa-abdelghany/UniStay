import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Shared with `functions/test/search-parity.test.js`, so that the apps and the assistant cannot
/// read the same text differently without a test failing.
final Map<String, dynamic> _cases =
    jsonDecode(File('test/fixtures/search_cases.json').readAsStringSync()) as Map<String, dynamic>;

List<List<Object>> _table(Map<String, List<String>> table) => [
      for (final MapEntry(:key, :value) in table.entries) [key, value],
    ];

void main() {
  group('agreement with the assistant', () {
    test('the word tables are the ones the assistant holds', () {
      final tables = {
        'universities': SearchVocabulary.universities,
        'types': SearchVocabulary.types,
        'genders': SearchVocabulary.genders,
        'amenities': SearchVocabulary.amenities,
        'areas': SearchVocabulary.areas,
        'sorts': SearchVocabulary.sorts,
      };
      final shared = _cases['vocabulary'] as Map<String, dynamic>;
      expect(tables.keys, shared.keys);
      for (final MapEntry(:key, :value) in tables.entries) {
        expect(_table(value), shared[key], reason: key);
      }
      // What the tables name exists in the app.
      expect(Catalog.selectableUniversities, containsAll(SearchVocabulary.universities.keys));
      expect(SearchVocabulary.types.keys.toSet(), {for (final t in PropertyType.values) t.label});
      expect({for (final a in Catalog.amenities) a.id}, containsAll(SearchVocabulary.amenities.keys));
    });

    test('words are split and folded the same way', () {
      for (final c in _cases['words'] as List) {
        final [text as String, expected as List] = c as List;
        expect([for (final w in wordsOf(text)) [w.raw, w.folded, w.stem]], expected, reason: text);
      }
    });

    test('listing keywords are the same list', () {
      for (final c in _cases['keywords'] as List) {
        final [title, area, address, university, type] = ((c as Map)['fields'] as List).cast<String>();
        expect(
          Property.keywordsFor(
              title: title, area: area, address: address, university: university, typeLabel: type),
          c['keywords'],
          reason: title,
        );
      }
    });

    test('walking times are worked out the same way', () {
      for (final c in _cases['walking'] as List) {
        final [km as num, minutes as num] = c as List;
        expect(walkingMinutes(km.toDouble()), minutes, reason: '$km km');
      }
    });

    test('every shared sentence is read the same way, and leaves the same words', () {
      final areas = (_cases['areas'] as List).cast<String>();
      for (final c in _cases['sentences'] as List) {
        final text = (c as Map)['text'] as String;
        final p = parseSearch(text, areas: areas);
        expect(
          {
            'university': p.university,
            'type': p.type?.label,
            'gender': p.gender?.label,
            'amenities': p.amenities,
            'area': p.area,
            'sort': p.sort,
            'minRent': p.minRent,
            'maxRent': p.maxRent,
            'walkMinutes': p.walkMinutes,
          },
          c['parsed'],
          reason: text,
        );
        expect(p.rest, c['rest'], reason: 'words left of "$text"');
      }
    });
  });

  test('without areas, the words of an area are simply searched for', () {
    final p = parseSearch('flat in Dokki');
    expect(p.area, isNull);
    expect(p.rest, 'Dokki');
  });

  group('a sentence as filters', () {
    ({FilterState filters, List<SearchChip> chips}) apply(String text,
            [FilterState base = FilterState.defaults]) =>
        applyParsedSearch(parseSearch(text), base);

    test('sets the fields it names, one chip each', () {
      final r = apply('furnished private room for girls near MSA with wifi under 3500');
      expect(r.filters.university, 'MSA University, October');
      expect(r.filters.type, PropertyType.privateRoom);
      expect(r.filters.gender, GenderPref.female);
      expect(r.filters.furnished, FurnishedFilter.furnished);
      expect(r.filters.amenities, ['Wi-Fi']);
      expect((r.filters.minRent, r.filters.maxRent), (0, 3500));
      expect(r.chips, const [
        SearchChip(SearchChipKind.university),
        SearchChip(SearchChipKind.type),
        SearchChip(SearchChipKind.gender),
        SearchChip(SearchChipKind.amenity, 'Wi-Fi'),
        SearchChip(SearchChipKind.furnished),
        SearchChip(SearchChipKind.price),
      ]);
    });

    test('keeps the filters it does not name', () {
      const base = FilterState(minRooms: 2, amenities: ['Parking'], sortBy: SortBy.rating);
      final r = apply('flat with wifi', base);
      expect(r.filters.minRooms, 2);
      expect(r.filters.sortBy, SortBy.rating, reason: 'a sort wish does not change the order');
      expect(r.filters.amenities, ['Parking', 'Wi-Fi']);
    });

    test('a sentence that names no filter has no chips', () {
      for (final text in ['Sunrise Residence', 'cheap', 'near', 'under 100', '']) {
        expect(apply(text).chips, isEmpty, reason: text);
      }
    });

    test('a price replaces the whole range; a maximum at the slider top is no maximum', () {
      const base = FilterState(minRent: 2000, maxRent: 3000);
      final over = apply('over 5000 egp', base);
      expect((over.filters.minRent, over.filters.maxRent), (5000, FilterState.rentSliderMax));
      final high = apply('under 15000', base);
      expect((high.filters.minRent, high.filters.maxRent), (0, FilterState.rentSliderMax));
      expect(high.chips, const [SearchChip(SearchChipKind.price)]);
    });

    test('removing a chip restores what was there before the sentence', () {
      const base = FilterState(type: PropertyType.bed, maxRent: 6000, amenities: ['Parking']);
      final r = apply('flat with wifi under 3000', base);
      var f = removeSearchChip(r.filters, base, const SearchChip(SearchChipKind.type));
      expect(f.type, PropertyType.bed);
      f = removeSearchChip(f, base, const SearchChip(SearchChipKind.price));
      expect(f.maxRent, 6000);
      f = removeSearchChip(f, base, const SearchChip(SearchChipKind.amenity, 'Wi-Fi'));
      expect(f.amenities, ['Parking']);
    });

    test('removing a chip that only repeated a filter clears it', () {
      const base = FilterState(
          university: 'MSA University, October', type: PropertyType.apartment, amenities: ['Wi-Fi']);
      final r = apply('flat near MSA with wifi', base);
      var f = r.filters;
      for (final chip in r.chips) {
        f = removeSearchChip(f, base, chip);
      }
      expect(f.toMap(), FilterState.defaults.toMap());
    });
  });
}
