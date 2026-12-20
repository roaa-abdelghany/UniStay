// Walking time and distances from a campus, chips for every filter, "Not interested", and the wider
// set of listings recommendations draw from.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/filters_screen.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/map_screen.dart';
import 'package:student_mobile/screens/search_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

const _msa = 'MSA University, October';
const _october = '6th of October University';
final _l = lookupAppLocalizations(const Locale('en'));

final _me = studentProfile.copyWith(university: _msa, budget: 5000);

/// Listed for [university], [north] km north of MSA's campus.
Property _p(String id, String title,
    {double north = 0.5, String university = _october, String landlord = 'landlord-1', bool hidden = false, bool paused = false}) {
  final campus = Catalog.locationOf(_msa)!;
  final lat = campus.lat + north / 111.19;
  return Property.fromMap(id, {
    ...sampleListing(id: id, title: title, landlordId: landlord, lat: lat, lng: campus.lng).toMap(),
    'university': university,
    'distanceKm': Property.distanceFor(university, lat, campus.lng),
    'hidden': hidden,
    'pausedByOwner': paused,
  });
}

class _Repo extends FakePropertyRepository {
  _Repo({super.listings = const [], this.extra = const []});

  /// What only the wider query finds.
  final List<Property> extra;

  final asked = <FilterState>[];
  final candidateCalls = <(String, int)>[];

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) {
    asked.add(filters);
    return super.search(filters, text, cursor: cursor, limit: limit);
  }

  @override
  Future<List<Property>> candidates(
      {required String university, required int budget, CandidateSlice slice = CandidateSlice.nearBudget}) async {
    // One entry for each load: the further slices follow only the first.
    if (slice != CandidateSlice.nearBudget) return const [];
    candidateCalls.add((university, budget));
    return extra;
  }
}

class _Users extends FakeUserRepository {
  _Users() : super(profile: _me);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _App = ({SearchCubit search, NotInterestedCubit hidden, _Repo repo});

Future<_App> _open(
  WidgetTester tester,
  Widget screen,
  _Repo repo, {
  Locale locale = const Locale('en'),
  double textScale = 0.6,
  List<BlockedUser> blocked = const [],
  Size size = const Size(360, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository();
  final services = buildServices(
      auth: auth, users: _Users(), properties: repo, chat: FakeChatRepository(blocked: blocked));
  final session = SessionCubit(auth: auth, users: services.users);
  final search = SearchCubit(session: session);
  final results = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
  final feed = HomeFeedCubit(session: session, properties: repo);
  final hidden = NotInterestedCubit(session: session, local: services.local);
  addTearDown(() async {
    await feed.close();
    await results.close();
    await search.close();
    await hidden.close();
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
          BlocProvider(create: (_) => CompareCubit()),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ),
  );
  await _frames(tester);
  return (search: search, hidden: hidden, repo: repo);
}

Finder _chip(String label) => find.widgetWithText(InputChip, label);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('"Not interested" is remembered', () {
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 40));

    test('for each account on the device, until reset, and is forgotten on sign out', () async {
      final auth = FakeAuthRepository();
      final local = LocalStore();
      final session = SessionCubit(auth: auth, users: _Users(), local: local);
      addTearDown(session.close);
      auth.emitUid(_me.id);
      await settle();
      final cubit = NotInterestedCubit(session: session, local: local);
      addTearDown(cubit.close);
      await settle();

      cubit
        ..hide('a')
        ..hide('b')
        ..hide('c')
        ..restore('b');
      await settle();
      expect(cubit.state, ['a', 'c']);

      final again = NotInterestedCubit(session: session, local: local);
      addTearDown(again.close);
      await settle();
      expect(again.state, ['a', 'c']);

      again.reset();
      await settle();
      expect((await local.read(_me.id, LocalStore.notInterested))!['ids'], isEmpty);

      cubit.hide('d');
      await settle();
      auth.emitUid(null);
      await settle();
      expect(cubit.state, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains(LocalStore.notInterested)), isEmpty);
    });

    test('only so many, the latest', () {
      final cubit = NotInterestedCubit();
      addTearDown(cubit.close);
      for (var i = 0; i <= NotInterestedCubit.limit; i++) {
        cubit.hide('$i');
      }
      expect(cubit.state, hasLength(NotInterestedCubit.limit));
      expect(cubit.state.first, '1');
    });
  });

  group('recommendations on the home screen', () {
    final listings = [for (var i = 1; i <= 4; i++) _p('l$i', 'Flat $i', north: i * 0.2)];

    testWidgets('"Not interested" removes a listing, and Undo brings it back', (tester) async {
      final app = await _open(tester, const HomeScreen(), _Repo(listings: listings));
      final before = deckTitles(tester);
      expect(before, hasLength(4));

      await tester.tap(refuseButton);
      await _frames(tester);

      expect(deckTitles(tester), before.sublist(1));
      // The deck says it itself: there is no message at the bottom of the screen.
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(undoButton);
      await _frames(tester);
      expect(deckTitles(tester), before);
      expect(app.hidden.state, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the ones left out can be brought back from "Why these?" and when none is left', (tester) async {
      final app = await _open(tester, const HomeScreen(), _Repo(listings: listings));
      app.hidden.hide('l1');
      await _frames(tester);

      await tester.tap(find.text(_l.recWhy));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l.recShowAgain));
      await tester.pumpAndSettle();
      expect(app.hidden.state, isEmpty);

      for (final p in listings) {
        app.hidden.hide(p.id);
      }
      await _frames(tester);
      expect(frontCard, findsNothing);
      expect(find.text(_l.recHiddenCount(4)), findsOneWidget);

      await tester.tap(find.text(_l.recShowAgain));
      await _frames(tester);
      expect(deckTitles(tester), hasLength(4));
    });

    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('the deck with its buttons fits (${locale.languageCode}, text x$scale)', (tester) async {
          final picks = <RecommendedListing>[
            for (final rec in computeRecommendations(_me, listings)) (rec: rec, property: listings.first),
          ];
          await _open(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: RecommendationsSection(
                  picks: [for (var i = 0; i < picks.length; i++) (rec: picks[i].rec, property: listings[i])],
                  campus: _msa,
                  hidden: 2,
                  onShowHidden: () {},
                  onRefuse: (_, __) => true,
                  onUndo: () {},
                  onRedo: () {},
                ),
              ),
            ),
            _Repo(),
            locale: locale,
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          final l = lookupAppLocalizations(locale);
          for (final label in [l.commonUndo, l.recNotInterested, l.recRedo]) {
            expect(find.byTooltip(label), findsOneWidget);
          }
          expect(find.text(l.recPosition(1, 3)), findsOneWidget);
        });
      }
    }

    testWidgets('draw from the wider query, and skip its hidden, paused and blocked listings', (tester) async {
      final repo = _Repo(extra: [
        _p('w1', 'Wider flat'),
        _p('w2', 'Hidden flat', hidden: true),
        _p('w4', 'Paused flat', paused: true),
        _p('w3', 'Blocked flat', landlord: 'blocked-one'),
      ]);
      await _open(tester, const HomeScreen(), repo,
          blocked: [const BlockedUser(id: 'blocked-one', name: 'B', createdAt: 0)]);

      expect(repo.candidateCalls, [(_msa, 5000)]);
      expect(deckTitles(tester), ['Wider flat']);
    });

    test('are asked for again when the budget changes', () async {
      final auth = FakeAuthRepository();
      final users = _LiveUsers();
      final repo = _Repo();
      final session = SessionCubit(auth: auth, users: users);
      addTearDown(session.close);
      final feed = HomeFeedCubit(session: session, properties: repo);
      addTearDown(feed.close);
      auth.emitUid(_me.id);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      users.change(_me.copyWith(budget: UserProfile.noBudget));
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(repo.candidateCalls, [(_msa, 5000), (_msa, UserProfile.noBudget)]);
    });
  });

  group('search', () {
    final near = _p('near', 'Near MSA', north: 0.4);
    final far = _p('far', 'Far from MSA', north: 3, university: _msa);

    // The test font is far wider than the app's, so the search screens are given a wide surface.
    const wide = Size(800, 2400);

    Future<void> submit(WidgetTester tester, String sentence) async {
      await tester.enterText(find.byType(TextField), sentence);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _frames(tester);
    }

    testWidgets('"10 minutes walk from MSA" finds other universities\' listings, with a removable chip',
        (tester) async {
      final app = await _open(tester, const SearchScreen(), _Repo(listings: [far, near]), textScale: 1, size: wide);

      await submit(tester, '10 minutes walk from MSA');

      final chip = _l.chipWalkFrom(10, shortUniversityLabel(_l, _msa));
      expect(_chip(chip), findsOneWidget);
      expect(find.text('Near MSA'), findsOneWidget);
      expect(find.text('Far from MSA'), findsNothing);
      // The distance is from the campus asked about, which is not the listing's own, with the walk.
      expect(find.text(distanceText(_l, 0.4, from: _msa)), findsOneWidget);
      expect(distanceText(_l, 0.4), '0.4 km · about 7 min walk');

      await tester.tap(find.byTooltip(_l.searchRemoveFilter(chip)));
      await _frames(tester);
      expect(find.byType(InputChip), findsNothing);
      expect(app.search.state.filters.toMap(), FilterState.defaults.toMap());
      expect(find.text('Far from MSA'), findsOneWidget);
    });

    test('removing a walk the sentence asked for brings back the campus chosen before it', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search
        ..updateFilters((f) => f.copyWith(distanceFrom: _october, sortBy: SortBy.distance))
        ..submit('10 minutes walk from MSA');
      expect(search.state.filters.distanceFrom, _msa);
      // What is remembered is the student's own.
      expect(search.state.ownFilters.distanceFrom, _october);

      search.removeChip(const SearchChip(SearchChipKind.walk));
      expect(search.state.filters.distanceFrom, _october);
      expect(search.state.filters.maxWalkMinutes, isNull);
    });

    testWidgets('every filter in place has a chip, however it was set', (tester) async {
      final app = await _open(tester, const SearchScreen(), _Repo(listings: [near]), textScale: 1, size: wide);

      app.search.updateFilters((f) => f.copyWith(distanceFrom: _msa, maxDistance: 2, minRooms: 2, maxRent: 6000));
      await _frames(tester);

      final within = _l.chipWithinKmOf('2', shortUniversityLabel(_l, _msa));
      expect(_chip(within), findsOneWidget);
      expect(_chip(_l.filtersMinRoomsValue(2)), findsOneWidget);
      expect(_chip(_l.filtersUpTo(formatEgp(6000))), findsOneWidget);

      await tester.tap(find.byTooltip(_l.searchRemoveFilter(within)));
      await _frames(tester);
      // The campus goes with the last limit measured from it.
      expect(app.search.state.filters.distanceFrom, isNull);
      expect(find.byType(InputChip), findsNWidgets(2));
    });

    testWidgets('the map shows the same chips', (tester) async {
      final app = await _open(tester, const MapScreen(), _Repo(listings: [near]),
          size: const Size(800, 1200));
      app.search.updateFilters((f) => f.copyWith(maxWalkMinutes: 20));
      await _frames(tester);

      expect(_chip(_l.chipWalk(20)), findsOneWidget);
    });

    testWidgets('nearest first over every university is measured from the student\'s campus', (tester) async {
      final repo = _Repo(listings: [far, near]);
      final app = await _open(tester, const SearchScreen(), repo, textScale: 1, size: wide);

      app.search.updateFilters((f) => f.copyWith(sortBy: SortBy.distance));
      await _frames(tester);

      expect(repo.asked.last.distanceFrom, _msa);
      // The student's own filters are not changed by it.
      expect(app.search.state.filters.distanceFrom, isNull);
      expect(find.text(_l.searchDistancesFrom(shortUniversityLabel(_l, _msa))), findsOneWidget);
      expect(tester.getTopLeft(find.text('Near MSA')).dy,
          lessThan(tester.getTopLeft(find.text('Far from MSA')).dy));

      // A limit set now is measured from that campus too, and its chip says so.
      app.search.updateFilters((f) => f.copyWith(maxDistance: 2));
      await _frames(tester);
      expect(_chip(_l.chipWithinKmOf('2', shortUniversityLabel(_l, _msa))), findsOneWidget);
      expect(repo.asked.last.distanceFrom, _msa);
    });

    testWidgets('the filters screen measures from a chosen university, over all universities', (tester) async {
      final app = await _open(tester, const FiltersScreen(), _Repo(), textScale: 1, size: const Size(400, 1600));
      app.search.updateFilters((f) => f.copyWith(university: _october));
      await _frames(tester);

      await tester.tap(find.text(_l.filtersOwnCampus));
      await tester.pumpAndSettle();
      await tester.tap(find.text(universityLabel(_l, _msa)).last);
      await tester.pumpAndSettle();

      expect(app.search.state.filters.distanceFrom, _msa);
      expect(app.search.state.filters.university, Catalog.allUniversities);
    });
  });
}

class _LiveUsers implements UserRepository {
  final _changes = StreamController<UserProfile?>.broadcast();
  UserProfile current = _me;

  void change(UserProfile next) {
    current = next;
    _changes.add(next);
  }

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
