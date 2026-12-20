// The university chosen on the home screen: every section of it follows the choice, which is the
// one Search, Map and Filters use.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:student_mobile/widgets/skeletons.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

const _msa = 'MSA University, October';
const _october = '6th of October University';
const _shams = 'Ain Shams University';
const _all = Catalog.allUniversities;
final _l = lookupAppLocalizations(const Locale('en'));

final _me = studentProfile.copyWith(university: _october, budget: 5000, recentlyViewed: ['o1', 'o2', 'm1']);

Property _p(String id, String university, double km, {bool featured = false}) => Property.fromMap(id, {
      ...sampleListing(id: id, title: 'Flat $id', landlordId: 'landlord-$id', featured: featured).toMap(),
      'university': university,
      'distanceKm': km,
      'featured': featured,
    });

final _listings = [
  _p('o1', _october, 0.4, featured: true),
  _p('o2', _october, 0.9, featured: true),
  _p('o3', _october, 1.5),
  _p('m1', _msa, 0.3, featured: true),
  _p('m2', _msa, 0.8, featured: true),
  _p('m3', _msa, 2.0),
];

/// Answers for a university in [held] wait until the test lets them through.
class _Repo extends FakePropertyRepository {
  _Repo({super.listings = const []});

  final held = <String, Completer<void>>{};
  final asked = <FilterState>[];
  int reads = 0;

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async {
    reads++;
    asked.add(filters);
    await held[filters.university]?.future;
    return super.search(filters, text, cursor: cursor, limit: limit);
  }

  @override
  Future<List<Property>> featured({int limit = 10}) {
    reads++;
    return super.featured(limit: limit);
  }

  @override
  Future<List<Property>> candidates(
          {required String university, required int budget, CandidateSlice slice = CandidateSlice.nearBudget}) async =>
      const [];
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _App = ({
  SearchCubit search,
  HomeFeedCubit feed,
  NotInterestedCubit hidden,
  SearchResultsCubit results,
  _Repo repo,
});

Future<_App> _open(WidgetTester tester, {_Repo? repository}) async {
  tester.view.physicalSize = const Size(500, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 0.7;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = repository ?? _Repo(listings: _listings);
  final auth = FakeAuthRepository();
  final users = FakeUserRepository(profile: _me);
  final services = buildServices(auth: auth, users: users, properties: repo);
  final session = SessionCubit(auth: auth, users: users);
  final search = SearchCubit(session: session, local: services.local);
  final results = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
  final feed = HomeFeedCubit(session: session, properties: repo, search: search);
  final hidden = NotInterestedCubit(session: session, local: services.local);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
    GoRoute(path: StudentRoutes.search, builder: (_, __) => const Scaffold(body: Text('search page'))),
  ]);
  addTearDown(() async {
    router.dispose();
    await hidden.close();
    await feed.close();
    await results.close();
    await search.close();
    await session.close();
  });
  auth.emitUid(_me.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider<SearchResultsCubit>.value(value: results),
          BlocProvider<HomeFeedCubit>.value(value: feed),
          BlocProvider<NotInterestedCubit>.value(value: hidden),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
  return (search: search, feed: feed, hidden: hidden, results: results, repo: repo);
}

/// Chooses [university] in the pill under the search box, as the student does.
Future<void> _choose(WidgetTester tester, String university) async {
  await tester.tap(find.byType(UniversityPill));
  await _frames(tester);
  await tester.tap(find.text(universityLabel(_l, university)).last);
  await _frames(tester);
}

/// The ids on the cards of type [T], in order.
List<String> _ids<T extends Widget>(WidgetTester tester, Property Function(T card) listing) =>
    [for (final card in tester.widgetList<T>(find.byType(T))) listing(card).id];

List<String> _featured(WidgetTester tester) => _ids<FeaturedPropertyCard>(tester, (c) => c.property);
List<String> _nearest(WidgetTester tester) => _ids<PropertyRowCard>(tester, (c) => c.property);
List<String> _viewed(WidgetTester tester) => _ids<CompactPropertyCard>(tester, (c) => c.property);
List<RecommendedListing> _deck(WidgetTester tester) =>
    tester.widget<RecommendationsSection>(find.byType(RecommendationsSection)).picks;
Set<String> _deckIds(WidgetTester tester) => {for (final pick in _deck(tester)) pick.property.id};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('with every university, listings of all are shown, measured from the student\'s campus',
      (tester) async {
    await _open(tester);

    expect(_deckIds(tester), {'o1', 'o2', 'o3', 'm1', 'm2', 'm3'});
    expect(_featured(tester), ['o1', 'o2', 'm1', 'm2']);
    expect(_viewed(tester), ['o1', 'o2', 'm1']);
    expect(tester.widget<RecommendationsSection>(find.byType(RecommendationsSection)).campus, _october);
    for (final row in tester.widgetList<PropertyRowCard>(find.byType(PropertyRowCard))) {
      expect(row.distanceFrom, _october);
    }
  });

  testWidgets('a chosen university rules every section, and the scoring, reasons and distances', (tester) async {
    final app = await _open(tester);

    await _choose(tester, _msa);

    expect(_deckIds(tester), {'m1', 'm2', 'm3'});
    expect(_featured(tester), ['m1', 'm2']);
    expect(_nearest(tester), ['m1', 'm2', 'm3']);
    // One matching listing is enough for "Continue looking" with a university chosen.
    expect(_viewed(tester), ['m1']);
    final section = tester.widget<RecommendationsSection>(find.byType(RecommendationsSection));
    expect(section.campus, _msa);
    for (final row in tester.widgetList<PropertyRowCard>(find.byType(PropertyRowCard))) {
      expect(row.distanceFrom, _msa);
    }
    final ranked = computeRecommendations(
      _me.copyWith(university: _msa),
      _listings.where((p) => p.university == _msa).toList(),
      limit: 3,
      page: 3,
      // What was viewed at other universities still says what the student likes.
      history: app.feed.state.history,
      // The chosen university is a filter now, and the ranking weighs how much of the filters a listing meets.
      filters: tester.element(find.byType(RecommendationsSection)).read<SearchCubit>().state.filters,
      filterCampus: _me.university,
    );
    expect([for (final pick in _deck(tester)) pick.rec.propertyId], [for (final r in ranked) r.propertyId]);
    expect([for (final pick in _deck(tester)) pick.rec.matchScore], [for (final r in ranked) r.matchScore]);
    expect(find.descendant(of: frontCard, matching: find.text(_l.recReasonMatchesAllFilters)),
        findsOneWidget);
    final front = _deck(tester).first.property;
    expect(find.descendant(of: frontCard, matching: find.text(distanceText(_l, front.distanceKm))), findsOneWidget);

    await _choose(tester, _all);
    expect(_deckIds(tester), hasLength(6));
  });

  testWidgets('while a choice loads nothing of the last one shows, and a late answer is ignored', (tester) async {
    final repo = _Repo(listings: _listings);
    final app = await _open(tester, repository: repo);
    final slow = repo.held[_msa] = Completer<void>();

    await _choose(tester, _msa);

    expect(find.byType(HomeSkeleton), findsOneWidget);
    expect(find.byType(DeckSkeleton), findsOneWidget);
    expect(find.byType(RecommendationsSection), findsNothing);
    expect(find.byType(FeaturedPropertyCard), findsNothing);
    expect(find.byType(PropertyRowCard), findsNothing);
    expect(find.byType(CompactPropertyCard), findsNothing);
    // The choice can still be changed.
    expect(find.byType(UniversityPill), findsOneWidget);

    await _choose(tester, _october);
    expect(_deckIds(tester), {'o1', 'o2', 'o3'});

    slow.complete();
    await _frames(tester);
    expect(app.feed.state.university, _october);
    expect(_deckIds(tester), {'o1', 'o2', 'o3'});
    expect(_nearest(tester), ['o1', 'o2', 'o3']);
  });

  testWidgets('a university without listings says so, and leads back to all of them', (tester) async {
    final app = await _open(tester);

    await _choose(tester, _shams);

    expect(find.text(_l.homeNoneForUniversity('Ain Shams University')), findsOneWidget);
    expect(find.byType(RecommendationsSection), findsNothing);
    expect(find.byType(CompactPropertyCard), findsNothing);
    expect(find.byType(PropertyRowCard), findsNothing);

    await tester.tap(find.text(_l.homeShowAllUniversities));
    await _frames(tester);
    expect(app.search.state.filters.university, _all);
    expect(_deckIds(tester), hasLength(6));
  });

  testWidgets('"Continue looking" is hidden when nothing viewed is of the chosen university', (tester) async {
    final listings = [..._listings, _p('s1', _shams, 0.5)];
    await _open(tester, repository: _Repo(listings: listings));

    await _choose(tester, _shams);

    expect(_deckIds(tester), {'s1'});
    expect(find.text(_l.homeContinueLooking), findsNothing);
  });

  testWidgets('"See all" of the nearest keeps the chosen university, nearest first', (tester) async {
    final app = await _open(tester);
    await _choose(tester, _msa);

    final header = find.widgetWithText(SectionHeader, _l.homeNearest);
    await tester.tap(find.descendant(of: header, matching: find.text(_l.commonSeeAll)));
    await _frames(tester);

    expect(find.text('search page'), findsOneWidget);
    expect(app.search.state.filters.university, _msa);
    expect(app.search.state.filters.sortBy, SortBy.distance);
    expect(app.search.state.filters.distanceFrom, isNull);
    expect([for (final p in app.results.state.items) p.id], ['m1', 'm2', 'm3']);
  });

  testWidgets('undo and redo never move a card of another university than the chosen one', (tester) async {
    final app = await _open(tester);
    bool enabled(Finder button) =>
        tester.widget<InkWell>(find.descendant(of: button, matching: find.byType(InkWell))).onTap != null;
    Future<String> refuse() async {
      final id = _deck(tester).first.property.id;
      await tester.tap(refuseButton);
      await _frames(tester);
      return id;
    }

    await _choose(tester, _msa);
    final msa = await refuse();
    await _choose(tester, _october);
    expect(enabled(undoButton), isFalse);
    final october = await refuse();

    await tester.tap(undoButton);
    await _frames(tester);
    expect(_deck(tester).first.property.id, october);
    expect(app.hidden.state, [msa]);
    expect(enabled(undoButton), isFalse);
    expect(_deckIds(tester), {'o1', 'o2', 'o3'});

    await _choose(tester, _msa);
    // What was undone at the other university is not redone here.
    expect(enabled(redoButton), isFalse);
    expect(_deckIds(tester), isNot(contains(msa)));
    await tester.tap(undoButton);
    await _frames(tester);
    expect(_deck(tester).first.property.id, msa);
    expect(app.hidden.state, isEmpty);
    expect(_deckIds(tester), {'m1', 'm2', 'm3'});

    await _choose(tester, _october);
    await tester.tap(redoButton);
    await _frames(tester);
    expect(app.hidden.state, [october]);
    expect(enabled(redoButton), isFalse);
  });

  testWidgets('a sentence, a chip and the distance filter change the home screen as they change Search',
      (tester) async {
    final app = await _open(tester);

    app.search.submit('MSA');
    await _frames(tester);
    expect(app.feed.state.university, _msa);
    expect(_deckIds(tester), {'m1', 'm2', 'm3'});
    expect(app.repo.asked.map((f) => f.university), contains(_msa));

    app.search.removeChip(const SearchChip(SearchChipKind.university));
    await _frames(tester);
    expect(app.feed.state.university, _all);

    // A walk from a university counts the listings of every university, measured from it.
    app.search.submit('10 minutes walk from MSA');
    await _frames(tester);
    expect(app.search.state.filters.university, _all);
    expect(app.search.state.filters.distanceFrom, _msa);
    expect(app.feed.state.university, _all);
    // Both lists have the one university's listing that close, and the home screen says no less.
    expect(app.results.state.items.map((p) => p.id), contains('m1'));
    expect(_deckIds(tester), hasLength(6));

    // Choosing in the pill measures from the listings' own university again.
    await _choose(tester, _october);
    expect(app.search.state.filters.distanceFrom, isNull);
    expect(app.results.state.items.every((p) => p.university == _october), isTrue);
  });

  test('the choice is remembered for the account, as the filters are', () async {
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 40));
    final auth = FakeAuthRepository();
    final users = FakeUserRepository(profile: _me);
    final local = LocalStore();
    final session = SessionCubit(auth: auth, users: users, local: local);
    addTearDown(session.close);
    auth.emitUid(_me.id);
    await settle();
    final search = SearchCubit(session: session, local: local);
    addTearDown(search.close);
    await settle();
    search.updateFilters((f) => withUniversity(f, _msa));
    await settle();

    final again = SearchCubit(session: session, local: local);
    addTearDown(again.close);
    final feed = HomeFeedCubit(session: session, properties: _Repo(listings: _listings), search: again);
    addTearDown(feed.close);
    await settle();

    expect(feed.state.university, _msa);
    expect(feed.state.pool.map((p) => p.id).toSet(), {'m1', 'm2', 'm3'});

    auth.emitUid(null);
    await settle();
    expect(feed.state.university, _all);
    expect(feed.state.isEmpty, isTrue);
  });

  test('nothing is read for a choice made while signed out', () async {
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: FakeUserRepository(profile: _me));
    final search = SearchCubit();
    final repo = _Repo(listings: _listings);
    final feed = HomeFeedCubit(session: session, properties: repo, search: search);
    addTearDown(() async {
      await feed.close();
      await search.close();
      await session.close();
    });
    auth.emitUid(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    search.updateFilters((f) => withUniversity(f, _msa));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(repo.reads, 0);
    expect(feed.state.university, _msa);
  });
}
