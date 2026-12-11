import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var now = DateTime(2026, 11, 1, 12);
  LocalStore store() => LocalStore(clock: () => now);

  Future<Set<String>> keys() async => (await SharedPreferences.getInstance()).getKeys();

  setUp(() {
    now = DateTime(2026, 11, 1, 12);
    SharedPreferences.setMockInitialValues({});
  });

  test('saves under v1/{uid}/{kind}, and another account reads nothing', () async {
    final local = store();
    await local.write('a', LocalStore.compare, {
      'ids': ['p1']
    });
    await local.write('a', LocalStore.bookingDraft('p1'), {'notes': 'hello'});
    await local.write('a', LocalStore.reviewDraft('p1'), {'comment': 'nice'});

    expect(await keys(), {'v1/a/compare', 'v1/a/draft/booking/p1', 'v1/a/draft/review/p1'});
    expect(await local.read('a', LocalStore.bookingDraft('p1')), {'notes': 'hello'});
    expect(await local.read('b', LocalStore.compare), isNull);
    expect(await local.read('b', LocalStore.bookingDraft('p1')), isNull);
    expect(await local.read('a', LocalStore.bookingDraft('p2')), isNull);
  });

  test('a draft is discarded after 14 days; filters and the comparison are not', () async {
    final local = store();
    final written = now;
    for (final kind in [
      LocalStore.bookingDraft('p1'),
      LocalStore.reviewDraft('p1'),
      LocalStore.searchFilters,
      LocalStore.compare,
    ]) {
      await local.write('a', kind, {'x': 1});
    }

    now = written.add(const Duration(days: 14));
    expect(await local.read('a', LocalStore.bookingDraft('p1')), {'x': 1});

    now = written.add(const Duration(days: 14, seconds: 1));
    expect(await local.read('a', LocalStore.bookingDraft('p1')), isNull);
    expect(await local.read('a', LocalStore.reviewDraft('p1')), isNull);
    expect(await local.read('a', LocalStore.searchFilters), {'x': 1});
    expect(await local.read('a', LocalStore.compare), {'x': 1});
    expect(await keys(), {'v1/a/search', 'v1/a/compare'}, reason: 'the expired drafts are removed');
  });

  test('writing a draft again starts its 14 days afresh', () async {
    final local = store();
    await local.write('a', LocalStore.bookingDraft('p1'), {'notes': 'one'});
    now = now.add(const Duration(days: 10));
    await local.write('a', LocalStore.bookingDraft('p1'), {'notes': 'two'});
    now = now.add(const Duration(days: 10));

    expect(await local.read('a', LocalStore.bookingDraft('p1')), {'notes': 'two'});
  });

  test('signing in removes what other accounts left and the old drafts, and nothing else', () async {
    SharedPreferences.setMockInitialValues({'unistay_language': 'ar'});
    final local = store();
    await local.write('a', LocalStore.compare, {'x': 1});
    await local.write('ab', LocalStore.compare, {'x': 2});
    await local.write('b', LocalStore.bookingDraft('old'), {'notes': 'old'});
    await local.write('b', LocalStore.searchFilters, {'x': 3});
    now = now.add(const Duration(days: 15));
    await local.write('b', LocalStore.bookingDraft('new'), {'notes': 'new'});

    await local.open('b');

    expect(await keys(), {'unistay_language', 'v1/b/search', 'v1/b/draft/booking/new'});
  });

  test('clearing removes that account only, and it cannot be written back until it signs in', () async {
    final local = store();
    await local.write('a', LocalStore.compare, {'x': 1});
    await local.write('ab', LocalStore.compare, {'x': 2});

    // Asked for before the clear, though not finished: it goes too.
    final pending = local.write('a', LocalStore.bookingDraft('p1'), {'notes': 'typing'});
    final cleared = local.clear('a');
    // A screen that is still closing.
    final late = local.write('a', LocalStore.bookingDraft('p2'), {'notes': 'late'});
    await Future.wait([pending, cleared, late]);

    expect(await keys(), {'v1/ab/compare'});

    await local.open('a');
    await local.write('a', LocalStore.compare, {'x': 3});
    expect(await local.read('a', LocalStore.compare), {'x': 3});
  });

  test('a value that cannot be read counts as nothing saved, and is removed', () async {
    SharedPreferences.setMockInitialValues({
      'v1/a/search': 'not json',
      'v1/a/compare': '{"value": 4, "savedAt": 0}',
      'v1/a/draft/booking/p1': '{"value": {"notes": "no date"}}',
      'v1/a/draft/review/p1': 12,
    });
    final local = store();

    expect(await local.read('a', LocalStore.searchFilters), isNull);
    expect(await local.read('a', LocalStore.compare), isNull);
    expect(await local.read('a', LocalStore.bookingDraft('p1')), isNull);
    expect(await local.read('a', LocalStore.reviewDraft('p1')), isNull);
    expect(await keys(), isEmpty);
  });
}
