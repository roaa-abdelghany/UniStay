// Paging a search around a campus, with the circles read from memory instead of Firestore.
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _msa = 'MSA University, October';

/// A listing of another university [km] north of MSA.
Property _at(String id, double km, {String landlord = ''}) {
  final campus = Catalog.locationOf(_msa)!;
  return Property.fromMap(id, {
    'title': id,
    'university': '6th of October University',
    'lat': campus.lat + km / 111.19,
    'lng': campus.lng,
    'distanceKm': 1,
    'monthlyRent': 3000,
    'rooms': 1,
    'type': 'Apartment',
    'landlordId': landlord.isEmpty ? id : landlord,
  });
}

class _Reads {
  _Reads(this.all);

  final List<Property> all;
  final circles = <(double, double?)>[];

  /// What a band of latitude gives: what lies in the circle, and some of what is farther, which
  /// comes again with a later circle.
  Future<AroundRead> call(double inner, double? outer, Object? from) async {
    circles.add((inner, outer));
    return (
      found: [
        for (final p in all)
          if (p.distanceTo(_msa)! > inner - 1 && (outer == null || p.distanceTo(_msa)! <= outer * 1.5)) p,
      ],
      reachKm: double.infinity,
      next: null,
    );
  }
}

Future<List<List<String>>> _pages(_Reads reads, FilterState filters, double? maxKm, int limit) async {
  final pages = <List<String>>[];
  AroundCursor? cursor;
  while (true) {
    final page = await pageAround(
      read: reads.call,
      filter: (found) => queryProperties(found, filters: filters),
      campus: _msa,
      maxKm: maxKm,
      cursor: cursor,
      limit: limit,
    );
    pages.add([for (final p in page.items) p.id]);
    if (!page.hasMore) return pages;
    cursor = page.cursor! as AroundCursor;
    expect(pages.length, lessThan(20));
  }
}

void main() {
  const nearest = FilterState(distanceFrom: _msa, sortBy: SortBy.distance);
  final listings = [
    _at('k40', 40),
    _at('k4', 4),
    _at('k1', 1),
    _at('k12', 12),
    _at('k2', 2),
    _at('k25', 25),
    _at('k3b', 3.5),
  ];

  test('nearest first: pages follow each other by distance, each listing once', () async {
    final reads = _Reads(listings);
    final pages = await _pages(reads, nearest, null, 2);
    expect(pages.expand((p) => p), ['k1', 'k2', 'k3b', 'k4', 'k12', 'k25', 'k40']);
    expect(pages.take(3).every((p) => p.length == 2), isTrue);
    expect(reads.circles, [(0, 3), (3, 10), (10, 30), (30, null)]);
  });

  test('only as many circles are read as a page needs', () async {
    final reads = _Reads(listings);
    final page = await pageAround(
      read: reads.call,
      filter: (found) => queryProperties(found, filters: nearest),
      campus: _msa,
      maxKm: null,
      cursor: null,
      limit: 2,
    );
    expect([for (final p in page.items) p.id], ['k1', 'k2']);
    expect(page.hasMore, isTrue);
    expect(reads.circles, [(0, 3)]);
  });

  test('within a distance: that circle is read once and paged in the order asked for', () async {
    final reads = _Reads(listings);
    const filters = FilterState(distanceFrom: _msa, maxDistance: 5, sortBy: SortBy.distance);
    final pages = await _pages(reads, filters, 5, 3);
    expect(pages, [
      ['k1', 'k2', 'k3b'],
      ['k4'],
    ]);
    expect(reads.circles, [(0, 5)]);
  });

  group('a circle with more listings than one read takes', () {
    final campus = Catalog.locationOf(_msa)!;

    /// A listing of another university [north] km north of MSA (south when negative) and [east] km
    /// east of it.
    Property placed(String id, double north, [double east = 0]) => Property.fromMap(id, {
          'title': id,
          'university': '6th of October University',
          'lat': campus.lat + north / 111.19,
          'lng': campus.lng + east / 96.3,
          'distanceKm': 1,
          'monthlyRent': 3000,
          'rooms': 1,
          'type': 'Apartment',
          'landlordId': id,
        });

    // 40 far to the east, south of the campus within the first circle's band of latitude, which an
    // order from south to north gives first, and two right by the campus.
    final crowd = [
      for (var i = 0; i < 40; i++) placed('far-$i', -2.9 + i * 0.01, 20),
      placed('by-north', 0.4),
      placed('by-south', -0.5),
    ];

    /// Runs the queries as the database does, and reads with a small cap.
    Future<AroundRead> Function(double, double?, Object?) database(List<Property> all) {
      num value(Property p, String field) => field == 'lat' ? p.lat! : p.distanceKm;
      return (inner, outer, from) => readAround<Property>(
            campus: _msa,
            queries: aroundQueries(_msa, inner, outer),
            from: from,
            cap: 4,
            pageSize: 2,
            parse: (p) => p,
            value: value,
            fetch: (q, after, limit) async {
              final matching = [
                for (final p in all)
                  if ((q.university == null || p.university == q.university) &&
                      (q.from == null || (q.fromOpen ? value(p, q.field) > q.from! : value(p, q.field) >= q.from!)) &&
                      (q.to == null || (q.toOpen ? value(p, q.field) < q.to! : value(p, q.field) <= q.to!)))
                    p,
              ]..sort((a, b) {
                  final order = value(a, q.field).compareTo(value(b, q.field));
                  return q.descending ? -order : order;
                });
              final start = after == null ? 0 : matching.indexOf(after) + 1;
              return matching.skip(start).take(limit).toList();
            },
          );
    }

    Future<List<PropertyPage>> pagesOf(FilterState filters, double? maxKm, int limit) async {
      final read = database(crowd);
      final pages = <PropertyPage>[];
      AroundCursor? cursor;
      do {
        final page = await pageAround(
          read: read,
          filter: (found) => queryProperties(found, filters: filters),
          campus: _msa,
          maxKm: maxKm,
          cursor: cursor,
          limit: limit,
          maxCutReads: 2,
        );
        pages.add(page);
        cursor = page.cursor as AroundCursor?;
        expect(pages.length, lessThan(60));
      } while (pages.last.hasMore);
      return pages;
    }

    test('gives the nearest first, and every listing before saying there are no more', () async {
      final pages = await pagesOf(nearest, null, 2);
      final found = [for (final page in pages) ...page.items];
      expect(pages.first.items.map((p) => p.id), ['by-north', 'by-south']);
      expect(found.map((p) => p.id).toSet(), {for (final p in crowd) p.id});
      expect(found.length, crowd.length);
      final distances = [for (final p in found) p.distanceTo(_msa)!];
      expect(distances, [...distances]..sort());
    });

    test('within a distance: a page cut short says there is more, and nothing is lost', () async {
      const filters = FilterState(distanceFrom: _msa, maxDistance: 30, sortBy: SortBy.distance);
      final pages = await pagesOf(filters, 30, 100);
      expect(pages.first.items, isEmpty);
      expect(pages.first.hasMore, isTrue);
      final ids = [for (final page in pages) ...page.items.map((p) => p.id)];
      expect(ids.take(2), ['by-north', 'by-south']);
      expect(ids.toSet().length, crowd.length);
    });
  });

  test('nothing around: one empty last page', () async {
    expect(await _pages(_Reads(const []), nearest, null, 5), [<String>[]]);
  });
}
