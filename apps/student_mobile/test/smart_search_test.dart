// A typed sentence read as filters: the state, the paged results and the screens.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/filters_screen.dart';
import 'package:student_mobile/screens/search_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _msa = 'MSA University, October';
const _typeChip = SearchChip(SearchChipKind.type);
const _uniChip = SearchChip(SearchChipKind.university);
const _wifiChip = SearchChip(SearchChipKind.amenity, 'Wi-Fi');

/// Lets debounced timers and completed futures run.
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 40));

Property _listing(
  String id,
  String title, {
  PropertyType type = PropertyType.apartment,
  String university = _msa,
  List<String> amenities = const ['Wi-Fi'],
  List<NearbyServiceType> near = const [],
}) =>
    Property.fromMap(id, {
      ...sampleListing(id: id, title: title).toMap(),
      'type': type.label,
      'university': university,
      'amenities': amenities,
      'nearbyServices': [
        for (final t in near) {'name': 'x', 'type': t.value, 'distance': '100 m'},
      ],
    });

final _flat = _listing('flat', 'Palm Court', near: [NearbyServiceType.pharmacy]);
final _room = _listing('room', 'Sunrise Studio', type: PropertyType.privateRoom, amenities: const []);

/// Searches [listings] as the app does, and records each question.
class _Repo extends FakePropertyRepository {
  _Repo(List<Property> listings) : super(listings: listings);

  final asked = <(String, FilterState)>[];

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) {
    asked.add((text, filters));
    return super.search(filters, text, cursor: cursor, limit: limit);
  }
}

class _CountingSearch extends FakePropertyRepository {
  int searches = 0;

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) {
    searches++;
    return super.search(filters, text, cursor: cursor, limit: limit);
  }
}

(SearchCubit, SearchResultsCubit) _cubits(PropertyRepository repo) {
  final search = SearchCubit();
  final results = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
  addTearDown(search.close);
  addTearDown(results.close);
  return (search, results);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('a submitted sentence', () {
    test('sets filters with chips and searches the other words', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search
        ..setQuery('flat near MSA with wifi Palm')
        ..submit('flat near MSA with wifi Palm');

      expect(search.state.query, 'Palm');
      expect(search.state.filters.type, PropertyType.apartment);
      expect(search.state.filters.university, _msa);
      expect(search.state.filters.amenities, ['Wi-Fi']);
      expect(search.state.chips, [_uniChip, _typeChip, _wifiChip]);
    });

    test('that names no filter is searched for as typed', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search.submit('Sunrise Residence');

      expect(search.state.query, 'Sunrise Residence');
      expect(search.state.chips, isEmpty);
      expect(search.state.filters.toMap(), FilterState.defaults.toMap());
    });

    test('does not select what it rules out, nor search for it', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search.submit('flat without parking near MSA');

      expect(search.state.filters.amenities, isEmpty);
      expect(search.state.filters.type, PropertyType.apartment);
      expect(search.state.query, '');
      expect(search.state.chips, [_uniChip, _typeChip]);

      search
        ..resetAll()
        ..setQuery('without parking')
        ..submit('without parking');
      expect(search.state.query, '');
      expect(search.state.chips, isEmpty);
      expect(search.state.filters.toMap(), FilterState.defaults.toMap());
    });

    test('nobody signed in: no results are asked for', () async {
      final repo = _CountingSearch();
      final session = SessionCubit(auth: FakeAuthRepository(), users: FakeUserRepository());
      addTearDown(session.close);
      final search = SearchCubit(session: session);
      final results = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
      addTearDown(search.close);
      addTearDown(results.close);
      search.setQuery('palm');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(repo.searches, 0);
      expect(results.state.loading, isFalse);
    });

    test('replaces the filters of the sentence before it, keeping the student\'s own', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search
        ..updateFilters((f) => f.copyWith(minRooms: 2))
        ..submit('flat near MSA')
        ..submit('bed for girls');

      expect(search.state.filters.university, Catalog.allUniversities);
      expect(search.state.filters.type, PropertyType.bed);
      expect(search.state.filters.gender, GenderPref.female);
      expect(search.state.filters.minRooms, 2);
    });

    test('keeps its filters when only more words are searched for', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search
        ..submit('flat near MSA')
        ..setQuery('palm')
        ..submit('palm');

      expect(search.state.query, 'palm');
      expect(search.state.chips, [_uniChip, _typeChip]);
    });

    test('a chip can be removed; a filter the student changes loses its chip', () {
      final search = SearchCubit();
      addTearDown(search.close);
      search.submit('flat near MSA with wifi');

      search.removeChip(_typeChip);
      expect(search.state.filters.type, isNull);
      expect(search.state.chips, [_uniChip, _wifiChip]);

      search.updateFilters((f) => f.copyWith(university: 'Ain Shams University'));
      expect(search.state.chips, [_wifiChip]);
      search.updateFilters((f) => f.copyWith(sortBy: SortBy.newest));
      expect(search.state.chips, [_wifiChip]);

      search.resetFilters();
      expect(search.state.chips, isEmpty);
      expect(search.state.filters.toMap(), FilterState.defaults.toMap());
    });

    test('its filters are not remembered; the student\'s own are', () async {
      final auth = FakeAuthRepository();
      final local = LocalStore();
      final session = SessionCubit(auth: auth, users: FakeUserRepository(profile: studentProfile), local: local);
      addTearDown(session.close);
      auth.emitUid(studentProfile.id);
      await _settle();
      final search = SearchCubit(session: session, local: local);
      addTearDown(search.close);
      await _settle();

      search
        ..updateFilters((f) => f.copyWith(maxRent: 6000, type: PropertyType.bed))
        ..submit('flat near MSA under 3000')
        ..updateFilters((f) => f.copyWith(minRooms: 3));
      await _settle();

      final again = SearchCubit(session: session, local: local);
      addTearDown(again.close);
      await _settle();

      expect(again.state.filters.toMap(),
          const FilterState(maxRent: 6000, type: PropertyType.bed, minRooms: 3).toMap());
      expect(again.state.chips, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonEncode([for (final k in prefs.getKeys()) prefs.getString(k)]), isNot(contains('MSA')));
    });
  });

  group('results of a sentence', () {
    test('are searched with its filters', () async {
      final repo = _Repo([_flat, _room]);
      final (search, results) = _cubits(repo);
      await _settle();

      search.submit('flat near MSA with wifi');
      await _settle();

      expect(results.state.items.map((p) => p.id), ['flat']);
      expect(repo.asked.last.$1, '');
      expect(search.state.chips, hasLength(3));
    });

    test('that find nothing give way to the words as typed, which still find the listing', () async {
      // "Studio" reads as an apartment, but this listing is a room that has the word in its name.
      final repo = _Repo([_room]);
      final (search, results) = _cubits(repo);
      await _settle();
      repo.asked.clear();

      search
        ..setQuery('Sunrise Studio')
        ..submit('Sunrise Studio');
      await _settle();

      expect(results.state.items.map((p) => p.id), ['room']);
      expect(results.state.loading, isFalse);
      expect(search.state.query, 'Sunrise Studio');
      expect(search.state.chips, isEmpty);
      expect(search.state.filters.type, isNull);
      // Read as a sentence, then as typed, and not asked again for the search that took its place.
      expect(repo.asked.map((a) => (a.$1, a.$2.type)), [('Sunrise', PropertyType.apartment), ('Sunrise Studio', null)]);
    });

    test('keep their chips when the words as typed find nothing either', () async {
      final repo = _Repo([_flat]);
      final (search, results) = _cubits(repo);
      await _settle();

      search.submit('bed near MSA');
      await _settle();

      expect(results.state.items, isEmpty);
      expect(search.state.chips, [_uniChip, _typeChip]);
      expect(search.state.query, '');
    });

    test('are left empty once the student has changed the search', () async {
      final repo = _Repo([_room]);
      final (search, results) = _cubits(repo);
      await _settle();

      search
        ..submit('Sunrise Studio')
        ..updateFilters((f) => f.copyWith(sortBy: SortBy.newest));
      await _settle();

      expect(results.state.items, isEmpty);
      expect(search.state.chips, [_typeChip]);
    });

    test('that run out only on a later page give way then', () async {
      // The first page of the sentence is empty but the server has more, which then is empty too.
      final repo = ScriptedSearchRepository((text, cursor, call) async {
        if (text == 'Sunrise') {
          return cursor == null
              ? const PropertyPage(items: [], hasMore: true, cursor: 'next')
              : const PropertyPage(items: [], hasMore: false);
        }
        return PropertyPage(items: text.isEmpty ? const [] : [_room], hasMore: false);
      });
      final (search, results) = _cubits(repo);
      await _settle();

      search.submit('Sunrise Studio');
      await _settle();
      expect(results.state.hasMore, isTrue);
      expect(search.state.chips, [_typeChip]);

      await results.loadMore();
      await _settle();
      expect(results.state.items.map((p) => p.id), ['room']);
      expect(results.state.hasMore, isFalse);
      expect(search.state.query, 'Sunrise Studio');
      expect(repo.calls.map((c) => c.text), ['', 'Sunrise', 'Sunrise', 'Sunrise Studio']);
    });
  });

  group('screens', () {
    Future<(SearchCubit, _Repo)> pump(WidgetTester tester, Widget screen,
        {Locale? locale, List<String> recent = const []}) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = FakeAuthRepository();
      final repo = _Repo([_flat, _room]);
      final services = buildServices(
        auth: auth,
        users: FakeUserRepository(profile: studentProfile.copyWith(recentSearches: recent)),
        properties: repo,
      );
      final session = SessionCubit(auth: auth, users: services.users);
      final search = SearchCubit();
      addTearDown(session.close);
      addTearDown(search.close);
      auth.emitUid(studentProfile.id);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            RepositoryProvider<UniStayServices>.value(value: services),
            BlocProvider<SessionCubit>.value(value: session),
            BlocProvider<SearchCubit>.value(value: search),
            BlocProvider(create: (_) => SearchResultsCubit(search: search, properties: repo)),
            BlocProvider(create: (_) => CompareCubit()),
            BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            home: screen,
          ),
        ),
      );
      await _pumpResults(tester);
      return (search, repo);
    }

    String typed(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('submitting shows removable chips and leaves the other words in the box', (tester) async {
      final (search, _) = await pump(tester, const SearchScreen());
      await tester.enterText(find.byType(TextField), 'flat near MSA with wifi');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _pumpResults(tester);

      expect(typed(tester), '');
      expect(find.byType(InputChip), findsNWidgets(3));
      expect(find.widgetWithText(InputChip, 'Apartment'), findsOneWidget);
      expect(find.text('Palm Court'), findsOneWidget);
      expect(find.text('Sunrise Studio'), findsNothing);

      await tester.tap(find.byTooltip('Remove filter: Apartment'));
      await _pumpResults(tester);
      expect(search.state.filters.type, isNull);
      expect(find.byType(InputChip), findsNWidgets(2));

      await tester.tap(find.byTooltip('Remove filter: Wi-Fi'));
      await _pumpResults(tester);
      expect(find.text('Sunrise Studio'), findsOneWidget);
    });

    testWidgets('the chips are translated, and an Arabic sentence reads too', (tester) async {
      final l = lookupAppLocalizations(const Locale('ar'));
      final (search, _) = await pump(tester, const SearchScreen(), locale: const Locale('ar'));
      await tester.enterText(find.byType(TextField), 'شقة قريبة من MSA فيها واي فاي تحت ٥٠٠٠');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _pumpResults(tester);

      expect(typed(tester), '');
      expect(find.widgetWithText(InputChip, l.propertyTypeApartment), findsOneWidget);
      expect(find.widgetWithText(InputChip, l.filtersUpTo(formatEgp(5000))), findsOneWidget);
      expect(find.byTooltip(l.searchRemoveFilter(l.propertyTypeApartment)), findsOneWidget);
      expect(search.state.filters.maxRent, 5000);
      expect(find.text('Palm Court'), findsOneWidget);
    });

    testWidgets('a recent search is read like a submitted one', (tester) async {
      final (search, _) = await pump(tester, const SearchScreen(), recent: ['flat near MSA']);
      await tester.tap(find.text('flat near MSA'));
      await _pumpResults(tester);

      expect(typed(tester), '');
      expect(search.state.chips, [_uniChip, _typeChip]);
    });

    testWidgets('the filters screen offers the nearby kinds', (tester) async {
      final (search, _) = await pump(tester, const FiltersScreen());
      final pharmacy = find.byKey(const Key('near-pharmacy'));
      await tester.scrollUntilVisible(pharmacy, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(pharmacy);
      await tester.pump();
      expect(search.state.filters.near, NearbyServiceType.pharmacy);

      await tester.tap(find.byKey(const Key('near-any')));
      await tester.pump();
      expect(search.state.filters.near, isNull);
    });

    testWidgets('the nearby filter narrows the results', (tester) async {
      final (search, _) = await pump(tester, const SearchScreen());
      search.updateFilters((f) => f.copyWith(near: NearbyServiceType.pharmacy));
      await _pumpResults(tester);

      expect(find.text('Palm Court'), findsOneWidget);
      expect(find.text('Sunrise Studio'), findsNothing);
    });
  });
}

/// Past the search debounce, and the frames of the new list.
Future<void> _pumpResults(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}
