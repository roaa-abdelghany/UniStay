// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// The listing queries of [FirestorePropertyRepository] around a campus and for recommendations,
// against a stand-in that filters, orders and pages documents in memory as Firestore does.

typedef _Data = Map<String, dynamic>;

class _Db implements FirebaseFirestore {
  _Db(this.docs);

  final Map<String, _Data> docs;

  /// How many documents each query that ran was limited to.
  final limits = <int>[];

  /// How many documents the queries gave back, which is what Firestore bills.
  int read = 0;

  @override
  CollectionReference<_Data> collection(String path) => _Query(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Query implements CollectionReference<_Data> {
  _Query(this.db, {this.tests = const [], this.orders = const [], this.max, this.after});

  final _Db db;
  final List<bool Function(_Data)> tests;
  final List<({String field, bool descending})> orders;
  final int? max;
  final String? after;

  @override
  Query<_Data> where(Object field,
      {Object? isEqualTo,
      Object? isNotEqualTo,
      Object? isLessThan,
      Object? isLessThanOrEqualTo,
      Object? isGreaterThan,
      Object? isGreaterThanOrEqualTo,
      Object? arrayContains,
      Iterable<Object?>? arrayContainsAny,
      Iterable<Object?>? whereIn,
      Iterable<Object?>? whereNotIn,
      bool? isNull}) {
    bool compare(_Data d, bool Function(int c) holds, Object? bound) {
      final value = d[field];
      return value is num && holds(value.compareTo(bound! as num));
    }

    return _Query(db, orders: orders, max: max, after: after, tests: [
      ...tests,
      if (isEqualTo != null) (d) => d[field] == isEqualTo,
      if (isLessThan != null) (d) => compare(d, (c) => c < 0, isLessThan),
      if (isLessThanOrEqualTo != null) (d) => compare(d, (c) => c <= 0, isLessThanOrEqualTo),
      if (isGreaterThan != null) (d) => compare(d, (c) => c > 0, isGreaterThan),
      if (isGreaterThanOrEqualTo != null) (d) => compare(d, (c) => c >= 0, isGreaterThanOrEqualTo),
    ]);
  }

  @override
  Query<_Data> orderBy(Object field, {bool descending = false}) => _Query(db,
      tests: tests,
      max: max,
      after: after,
      orders: [...orders, (field: field as String, descending: descending)]);

  @override
  Query<_Data> limit(int limit) => _Query(db, tests: tests, orders: orders, after: after, max: limit);

  @override
  Query<_Data> startAfterDocument(DocumentSnapshot documentSnapshot) =>
      _Query(db, tests: tests, orders: orders, max: max, after: documentSnapshot.id);

  @override
  Future<QuerySnapshot<_Data>> get([GetOptions? options]) async {
    db.limits.add(max!);
    final found = [
      for (final MapEntry(:key, :value) in db.docs.entries)
        // A document without an ordered field is left out of the query.
        if (tests.every((t) => t(value)) && orders.every((o) => value[o.field] != null)) _Doc(key, value),
    ]..sort((a, b) {
        for (final o in orders) {
          final c = (a.data()[o.field] as num).compareTo(b.data()[o.field] as num);
          if (c != 0) return o.descending ? -c : c;
        }
        return a.id.compareTo(b.id);
      });
    final from = after == null ? 0 : found.indexWhere((d) => d.id == after) + 1;
    final page = found.skip(from).take(max!).toList();
    db.read += page.length;
    return _Snapshot(page);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot implements QuerySnapshot<_Data> {
  _Snapshot(this.docs);

  @override
  final List<QueryDocumentSnapshot<_Data>> docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements QueryDocumentSnapshot<_Data> {
  _Doc(this.id, this._data);

  @override
  final String id;
  final _Data _data;

  @override
  _Data data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage implements FirebaseStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _msa = 'MSA University, October';
const _october = '6th of October University';

/// A listing [km] north of MSA's campus (south when negative), listed for [university].
_Data _listing(double km,
    {String university = _october, String? landlord, int rent = 3000, bool pin = true, double? stored}) {
  final campus = Catalog.locationOf(_msa)!;
  final lat = campus.lat + km / 111.19;
  return {
    'university': university,
    if (pin) 'lat': lat,
    if (pin) 'lng': campus.lng,
    'distanceKm': stored ?? Property.distanceFor(university, lat, campus.lng),
    'monthlyRent': rent,
    'createdAt': rent,
    'rooms': 1,
    'type': 'Apartment',
    'landlordId': landlord ?? 'l$km$university',
  };
}

FirestorePropertyRepository _repo(_Db db) => FirestorePropertyRepository(db: db, storage: _Storage());

void main() {
  final listings = {
    'north': _listing(1.5),
    'south': _listing(-0.8),
    'band-but-far': {..._listing(0.2), 'lng': Catalog.locationOf(_msa)!.lng + 0.2},
    'own-no-pin': _listing(0, university: _msa, pin: false, stored: 1.2),
    'other-no-pin': _listing(0, pin: false, stored: 0.1),
    'mid': _listing(7),
    'own-mid': _listing(-8, university: _msa),
    'far': _listing(25),
    'farthest': _listing(-60),
  };

  test('within a distance of a campus: pins of every university, and its own listings without one', () async {
    final db = _Db(listings);
    final page = await _repo(db)
        .search(const FilterState(distanceFrom: _msa, maxDistance: 2, sortBy: SortBy.distance), '');

    expect([for (final p in page.items) p.id], ['south', 'own-no-pin', 'north']);
    expect(page.hasMore, isFalse);
    expect(db.limits, everyElement(100));
  });

  test('nearest first from a campus pages through every listing that can be measured, once', () async {
    final repo = _repo(_Db(listings));
    const filters = FilterState(distanceFrom: _msa, sortBy: SortBy.distance);
    final seen = <String>[];
    Object? cursor;
    var more = true;
    while (more) {
      final page = await repo.search(filters, '', cursor: cursor, limit: 3);
      seen.addAll([for (final p in page.items) p.id]);
      cursor = page.cursor;
      more = page.hasMore;
    }

    expect(seen, ['south', 'own-no-pin', 'north', 'mid', 'own-mid', 'band-but-far', 'far', 'farthest']);
  });

  test('more documents than one read are all read', () async {
    final many = {for (var i = 0; i < 230; i++) 'm${i.toString().padLeft(3, '0')}': _listing(0.1 + i * 0.004)};
    final page = await _repo(_Db(many))
        .search(const FilterState(distanceFrom: _msa, maxDistance: 2), '', limit: 300);

    expect(page.items, hasLength(230));
  });

  test('the nearest to a campus are of any university, two places for each landlord', () async {
    final db = _Db({
      'a1': _listing(0.1, landlord: 'a'),
      'a2': _listing(0.2, landlord: 'a'),
      'a3': _listing(0.3, landlord: 'a'),
      'own': _listing(0.4, university: _msa),
      'far': _listing(40),
    });
    final nearest = await _repo(db).nearest(university: _msa, limit: 4);

    expect([for (final p in nearest) p.id], ['a1', 'a2', 'own', 'far']);
  });

  group('candidates for recommendations', () {
    final priced = {
      for (var i = 0; i < 80; i++) 'own$i': _listing(i * 0.1, university: _msa, rent: 1000 + i * 50),
      for (var i = 0; i < 60; i++) 'other$i': _listing(i * 0.1, rent: 1010 + i * 50),
    };

    test('are within the budget, a slice at a time, one bounded query each', () async {
      final db = _Db(priced);
      final repo = _repo(db);
      Future<List<Property>> slice(CandidateSlice s) =>
          repo.candidates(university: _msa, budget: 4000, slice: s);

      final near = await slice(CandidateSlice.nearBudget);
      expect(db.limits, [30]);
      expect(near.every((p) => p.university == _msa && p.monthlyRent <= 4000), isTrue);
      expect(near.first.monthlyRent, 4000);

      final cheap = await slice(CandidateSlice.cheaper);
      expect(cheap.every((p) => p.university == _msa), isTrue);
      expect(cheap.first.monthlyRent, 1000);

      final elsewhere = await slice(CandidateSlice.elsewhere);
      expect(elsewhere.any((p) => p.university == _october), isTrue);
      expect(elsewhere.every((p) => p.monthlyRent <= 4000), isTrue);
      expect(db.limits, [30, 20, 30]);
    });

    test('without a budget are the newest of the campus, and there is no further slice', () async {
      final db = _Db(priced);
      final repo = _repo(db);
      final found = await repo.candidates(university: _msa, budget: UserProfile.noBudget);

      expect(db.limits, [30]);
      expect(found, hasLength(30));
      expect(found.every((p) => p.university == _msa), isTrue);
      expect(found.first.monthlyRent, 1000 + 79 * 50);
      for (final s in [CandidateSlice.cheaper, CandidateSlice.elsewhere]) {
        expect(await repo.candidates(university: _msa, budget: UserProfile.noBudget, slice: s), isEmpty);
      }
      expect(db.limits, [30]);
    });
  });

  group('nearest first reads only as far as it must', () {
    // 600 listings up to 4 km away, north, south and of the campus's own university.
    final crowd = {
      for (var i = 0; i < 200; i++) 'n$i': _listing(0.01 + i * 0.02),
      for (var i = 0; i < 200; i++) 's$i': _listing(-(0.012 + i * 0.02)),
      for (var i = 0; i < 200; i++) 'o$i': _listing(0.021 + i * 0.02, university: _msa),
    };
    const filters = FilterState(distanceFrom: _msa, sortBy: SortBy.distance);

    test('a page of 20 costs at most 40 documents a query', () async {
      final db = _Db(crowd);
      final page = await _repo(db).search(filters, '');

      expect(page.items, hasLength(20));
      expect(db.limits, [40, 40, 40]);
      expect(db.read, 120);
      final all = queryProperties(
          [for (final MapEntry(:key, :value) in crowd.entries) Property.fromMap(key, value)],
          filters: filters);
      expect([for (final p in page.items) p.distanceTo(_msa)], [for (final p in all.take(20)) p.distanceTo(_msa)]);
    });

    test('the ten nearest for the home screen cost at most 20 documents a query', () async {
      final db = _Db(crowd);
      final found = await _repo(db).nearest(university: _msa);

      expect(found, hasLength(10));
      expect(db.read, lessThanOrEqualTo(60));
    });

    test('load more still reaches every listing, in order and once, also past a lopsided crowd', () async {
      final campus = Catalog.locationOf(_msa)!;
      final lopsided = {
        ...crowd,
        // Far to the east in a narrow band of latitude: read by it, certain only much later.
        for (var i = 0; i < 400; i++) 'e$i': {..._listing(0.001 + i * 0.0001), 'lng': campus.lng + 0.2 + i * 0.0001},
        'far': _listing(55),
      };
      final db = _Db(lopsided);
      final repo = _repo(db);
      final found = <Property>[];
      Object? cursor;
      var more = true;
      var pages = 0;
      while (more) {
        final page = await repo.search(filters, '', cursor: cursor);
        found.addAll(page.items);
        cursor = page.cursor;
        more = page.hasMore;
        expect(++pages, lessThan(200));
      }

      expect({for (final p in found) p.id}, lopsided.keys.toSet());
      expect(found, hasLength(lopsided.length));
      final distances = [for (final p in found) p.distanceTo(_msa)!];
      expect(distances, [...distances]..sort());
    });
  });

  group('listings to compare rents with', () {
    Map<String, dynamic> flat(String area, int i) =>
        {..._listing(0.1 + i * 0.01, university: _msa, rent: 3000 + i), 'area': area};
    final subject = Property.fromMap('subject', flat('Hosary', 0));

    test('are the area\'s alone when they are enough, read once while the app runs', () async {
      final db = _Db({for (var i = 0; i < 80; i++) 'a$i': flat('Hosary', i)});
      final repo = _repo(db);

      final first = await repo.comparable(subject);
      expect(first, hasLength(30));
      expect(db.limits, [30]);
      expect(await repo.comparable(subject), hasLength(30));
      expect(db.limits, [30]);
      expect(PriceGuide.of(subject, first)!.scope, PriceScope.area);
    });

    test('ask the university only when the area has too few', () async {
      final db = _Db({
        for (var i = 0; i < 3; i++) 'a$i': flat('Hosary', i),
        for (var i = 0; i < 50; i++) 'b$i': flat('Elsewhere', i),
      });
      final repo = _repo(db);

      final found = await repo.comparable(subject);
      expect(db.limits, [30, 30]);
      expect(PriceGuide.of(subject, found)!.scope, PriceScope.university);
      await repo.comparable(subject);
      expect(db.limits, [30, 30]);
    });
  });
}
