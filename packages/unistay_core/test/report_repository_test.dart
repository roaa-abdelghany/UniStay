// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// The queries and writes of [FirestoreReportRepository], and the open-report counts of
// [FirestoreAdminRepository], against hand-written stand-ins for the few Firestore calls they make.

class _Db implements FirebaseFirestore {
  /// The queries listened to or counted, in the words of [_Query.text].
  final asked = <String>[];

  /// What a count of each query answers.
  final counts = <String, int>{};

  /// Whether the stored document is there, and what a write to it is refused with.
  bool exists = true;
  String? refusal;

  /// The writes accepted: (collection/id, data).
  final writes = <(String, Map<Object?, Object?>)>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(this, path);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Query implements Query<Map<String, dynamic>> {
  _Query(this.db, this.text);

  final _Db db;
  final String text;

  @override
  Query<Map<String, dynamic>> where(Object field,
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
      bool? isNull}) =>
      _Query(db, '$text where $field ${whereIn == null ? '== $isEqualTo' : 'in $whereIn'}');

  @override
  Query<Map<String, dynamic>> orderBy(Object field, {bool descending = false}) =>
      _Query(db, '$text by $field${descending ? ' desc' : ''}');

  @override
  Query<Map<String, dynamic>> limit(int limit) => _Query(db, '$text limit $limit');

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots(
      {bool includeMetadataChanges = false, ListenSource source = ListenSource.defaultSource}) {
    db.asked.add(text);
    return const Stream.empty();
  }

  @override
  AggregateQuery count() => _Count(db, text);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Collection extends _Query implements CollectionReference<Map<String, dynamic>> {
  _Collection(super.db, super.text);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Doc(db, '$text/$id');
}

class _Count implements AggregateQuery {
  _Count(this.db, this.text);

  final _Db db;
  final String text;

  @override
  Future<AggregateQuerySnapshot> get({AggregateSource source = AggregateSource.server}) async {
    db.asked.add(text);
    return _CountSnapshot(db.counts[text] ?? 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountSnapshot implements AggregateQuerySnapshot {
  _CountSnapshot(this.count);

  @override
  final int count;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.db, this.path);

  final _Db db;

  @override
  final String path;

  void _write(Map<Object?, Object?> data) {
    final code = db.refusal;
    if (code != null) throw FirebaseException(plugin: 'cloud_firestore', code: code);
    db.writes.add((path, data));
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async => _write(data);

  @override
  Future<void> update(Map<Object, Object?> data) async => _write(data);

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async => _Snapshot(db.exists);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _Snapshot(this.exists);

  @override
  final bool exists;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _report = ReviewReport(
  id: '',
  reviewId: 'p1__s2',
  propertyId: 'p1',
  authorId: 's2',
  reporterId: 'll1',
  text: 'Rude words.',
  reason: 'Spam or scam',
  status: 'open',
  createdAt: 1,
);

void main() {
  late _Db db;
  late FirestoreReportRepository reports;

  setUp(() {
    db = _Db();
    reports = FirestoreReportRepository(db);
  });

  Matcher refused(String code) => throwsA(isA<AppFailure>().having((e) => e.code, 'code', code));

  test('open reports of each kind are asked for apart from the others, newest first, up to the limit', () {
    reports.watchOpen();
    reports.watchOpenMessages(limit: 100);
    reports.watchOpenReviews(limit: 150);

    expect(db.asked, [
      'reports where status == open by createdAt desc limit 50',
      'messageReports where status == open by createdAt desc limit 100',
      'reviewReports where status == open by createdAt desc limit 150',
    ]);
  });

  test('closed reports are a separate, capped query; dismissed message reports are among them', () {
    reports.watchResolved();
    reports.watchClosedMessages();
    reports.watchResolvedReviews();

    expect(db.asked, [
      'reports where status == resolved by createdAt desc limit 100',
      'messageReports where status in [resolved, dismissed] by createdAt desc limit 100',
      'reviewReports where status == resolved by createdAt desc limit 100',
    ]);
  });

  test('a review report is stored under the review and reporter', () async {
    await reports.submitReview(_report);

    final (path, data) = db.writes.single;
    expect(path, 'reviewReports/p1__s2__ll1');
    expect(data, _report.toMap());
  });

  test('a refused review report reads as already reported, another failure as not sent', () async {
    db.refusal = 'permission-denied';
    await expectLater(reports.submitReview(_report), refused(FailureCodes.reviewAlreadyReported));
    db.refusal = 'unavailable';
    await expectLater(reports.submitReview(_report), refused(FailureCodes.reportNotSent));
  });

  test('resolving changes the status only', () async {
    await reports.resolveReview('p1__s2__ll1');

    final (path, data) = db.writes.single;
    expect((path, data.length, data['status']), ('reviewReports/p1__s2__ll1', 1, 'resolved'));
  });

  test('a report the server already removed with its review needs no resolving', () async {
    db
      ..refusal = 'not-found'
      ..exists = false;
    await reports.resolveReview('p1__s2__ll1');

    // One that is still there has failed to resolve.
    db.exists = true;
    await expectLater(reports.resolveReview('p1__s2__ll1'), throwsA(isA<FirebaseException>()));
  });

  test('the open reports of the overview are counted by the server, all three kinds together', () async {
    db.counts.addAll({
      'reports where status == open': 300,
      'messageReports where status == open': 20,
      'reviewReports where status == open': 1,
    });
    final admin = FirestoreAdminRepository(db);

    expect((await admin.counts()).openReports, 321);
    final breakdown = await admin.breakdown();
    expect(
      (breakdown.openListingReports, breakdown.openMessageReports, breakdown.openReviewReports),
      (300, 20, 1),
    );
  });
}
