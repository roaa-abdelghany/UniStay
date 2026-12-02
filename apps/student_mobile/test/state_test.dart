import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// Every uid gets its own student profile, so a sign-in as someone else is visible to the cubits.
class _ProfilePerUid implements UserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(UserProfile(
        id: uid,
        name: 'Student $uid',
        email: '$uid@example.com',
        role: UserRole.student,
        phone: '',
        favorites: const [],
      ));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  test('compare selection and search text start over when another account signs in', () async {
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _ProfilePerUid());
    addTearDown(session.close);
    auth.emitUid('first');
    await _settle();

    final compare = CompareCubit(session: session);
    final search = SearchCubit(session: session);
    addTearDown(compare.close);
    addTearDown(search.close);
    compare.toggle('p1');
    search.setQuery('abc');

    auth.emitUid('second');
    await _settle();

    expect(compare.state, isEmpty);
    expect(search.state.query, '');
  });

  test('search results come back after signing out and in again, and a reset searches afresh', () async {
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _ProfilePerUid());
    addTearDown(session.close);
    auth.emitUid('first');
    await _settle();

    final search = SearchCubit(session: session);
    final repository = ScriptedSearchRepository(
        (_, __, ___) async => PropertyPage(items: [sampleListing()], hasMore: false));
    final results = SearchResultsCubit(search: search, properties: repository, debounce: Duration.zero);
    addTearDown(results.close);
    addTearDown(search.close);
    await _settle();
    expect(results.state.items, hasLength(1));

    // Nothing was typed or filtered, so the search is the same empty one throughout.
    for (var round = 0; round < 2; round++) {
      auth.emitUid(null);
      await _settle();
      expect(results.state.items, isEmpty);
      auth.emitUid('first');
      await _settle();
      expect(results.state.items, hasLength(1), reason: 'round $round');
    }

    // "Reset filters" on an empty search asks again too, each time.
    for (var i = 0; i < 2; i++) {
      final asked = repository.calls.length;
      search.resetAll();
      await _settle();
      expect(repository.calls.length, asked + 1);
    }
  });

  test('the home feed loads for the signed-in campus and unions the candidate pages', () async {
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _ProfilePerUid());
    addTearDown(session.close);
    final listings = [
      sampleListing(id: 'uni-a', lat: 30.0, lng: 31.0),
      sampleListing(id: 'uni-b', lat: 30.0, lng: 31.0),
    ];
    final feed = HomeFeedCubit(
      session: session,
      properties: FakePropertyRepository(listings: listings),
    );
    addTearDown(feed.close);
    auth.emitUid('student-x');
    await _settle();
    await _settle();

    expect(feed.state.loading, isFalse);
    expect(feed.state.failed, isFalse);
    expect(feed.state.nearest.map((p) => p.id), ['uni-a', 'uni-b']);
    expect(feed.state.candidates.map((p) => p.id), ['uni-a', 'uni-b']);
  });
}
