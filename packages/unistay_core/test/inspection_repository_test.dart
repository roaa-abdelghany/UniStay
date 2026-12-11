// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// What [FirestoreAdminRepository.setInspection] writes, and when it writes nothing, against
// hand-written stand-ins for the few Firestore calls it makes.

class _Db implements FirebaseFirestore {
  /// The stored listing, or null once removed.
  Map<String, dynamic>? listing = {
    'title': 'Flat',
    'address': '1 St',
    'university': 'Cairo University, Giza',
    'lat': 30.03,
    'lng': 31.21,
  };

  /// The writes of the transaction: ('update' or 'set', collection, data).
  final writes = <(String, String, Map<Object?, Object?>)>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(path);

  @override
  Future<T> runTransaction<T>(TransactionHandler<T> handler,
          {Duration timeout = const Duration(seconds: 30), int maxAttempts = 5}) =>
      handler(_Transaction(this));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.path);

  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Doc(path, id ?? 'new');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.collectionPath, this.id);

  final String collectionPath;

  @override
  final String id;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot<T> implements DocumentSnapshot<T> {
  _Snapshot(this._data);

  final T? _data;

  @override
  T? data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transaction implements Transaction {
  _Transaction(this.db);

  final _Db db;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(DocumentReference<T> documentReference) async =>
      _Snapshot<T>(db.listing as T?);

  @override
  Transaction update(DocumentReference documentReference, Map<Object, Object?> data) {
    db.writes.add(('update', (documentReference as _Doc).collectionPath, data));
    return this;
  }

  @override
  Transaction set<T>(DocumentReference<T> documentReference, T data, [SetOptions? options]) {
    db.writes.add(('set', (documentReference as _Doc).collectionPath, data as Map<Object?, Object?>));
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _mark = Inspection(date: '2026-11-20', note: 'Visited.', at: 1000);

void main() {
  late _Db db;
  late FirestoreAdminRepository admin;
  late Property seen;

  setUp(() {
    db = _Db();
    admin = FirestoreAdminRepository(db);
    seen = Property.fromMap('p1', db.listing!);
  });

  Matcher refused(String code) => throwsA(isA<AppFailure>().having((e) => e.code, 'code', code));

  test('a mark and its log entry are written together', () async {
    await admin.setInspection(seen, _mark, adminId: 'admin-1');

    final [(markKind, markAt, mark), (logKind, logAt, log)] = db.writes;
    expect((markKind, markAt), ('update', 'properties'));
    expect(mark, {'inspection': _mark.toMap()});
    expect((logKind, logAt), ('set', 'adminLog'));
    expect(log['adminId'], 'admin-1');
    expect(log['action'], 'listing_inspected');
    expect(log['targetId'], 'p1');
    expect(log['summary'], 'Flat · 2026-11-20 · Visited.');
  });

  test('a listing rewritten since the administrator saw it is not marked', () async {
    for (final change in <Map<String, dynamic>>[
      {'title': 'Another'},
      {'address': '2 St'},
      {'university': 'Ain Shams University'},
      {'lat': 30.04},
    ]) {
      db.listing = {...db.listing!, ...change};
      await expectLater(
          admin.setInspection(seen, _mark, adminId: 'admin-1'), refused(FailureCodes.listingChanged));
      db.listing = {...db.listing!, 'title': 'Flat', 'address': '1 St', 'lat': 30.03,
        'university': 'Cairo University, Giza'};
    }
    expect(db.writes, isEmpty);
    // Another price or description is the same place.
    db.listing = {...db.listing!, 'monthlyRent': 9000, 'description': 'New'};
    await admin.setInspection(seen, _mark, adminId: 'admin-1');
    expect(db.writes, hasLength(2));
  });

  test('removing a mark is logged, even after the listing was rewritten', () async {
    db.listing = {...db.listing!, 'title': 'Another', 'inspection': _mark.toMap()};

    await admin.setInspection(seen, null, adminId: 'admin-1');

    final [(_, _, change), (_, _, log)] = db.writes;
    expect(change.keys, ['inspection']);
    expect(change['inspection'], isA<FieldValue>());
    expect(log['action'], 'listing_inspection_removed');
    expect(log['summary'], 'Another');
  });

  test('removing a mark that is already gone writes and logs nothing', () async {
    await admin.setInspection(seen, null, adminId: 'admin-1');

    expect(db.writes, isEmpty);
  });

  test('a removed listing is neither marked nor unmarked', () async {
    db.listing = null;

    for (final mark in [_mark, null]) {
      await expectLater(
          admin.setInspection(seen, mark, adminId: 'admin-1'), refused(FailureCodes.listingUnavailable));
    }
    expect(db.writes, isEmpty);
  });
}
