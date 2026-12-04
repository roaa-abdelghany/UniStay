// The home header that collapses, sections with too little to show, the listing page's amenities and
// landlord card, the compact filter chips, and lists that say they could not be read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:student_mobile/screens/filters_screen.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/screens/saved_screens.dart';
import 'package:student_mobile/screens/search_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fails whatever is named in [failing] until the name is taken out.
class _Failing extends FakePropertyRepository {
  _Failing(this.failing) : super(listings: [sampleListing(id: 'l1', title: 'Flat 1')]);

  final Set<String> failing;

  @override
  Future<List<Property>> byIds(List<String> ids) =>
      failing.contains('byIds') ? Future.error(StateError('unavailable')) : super.byIds(ids);

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) =>
      failing.contains('search')
          ? Future.error(StateError('unavailable'))
          : super.search(filters, text, cursor: cursor, limit: limit);

  @override
  Stream<Property?> watchById(String id) =>
      failing.contains('watchById') ? Stream.error(StateError('unavailable')) : super.watchById(id);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  UniStayServices services, {
  Size size = const Size(800, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's.
  tester.platformDispatcher.textScaleFactorTestValue = 0.7;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final search = SearchCubit();
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => screen)]);
  addTearDown(() async {
    router.dispose();
    await session.close();
    await search.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider(create: (_) => HomeFeedCubit(session: session, properties: services.properties)),
          BlocProvider(create: (_) => SearchResultsCubit(search: search, properties: services.properties)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => CompareCubit()),
          BlocProvider(create: (_) => NotInterestedCubit()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
}

/// The home screen for a student who viewed [viewed] of [count] listings, [featured] of them featured.
Future<void> _home(WidgetTester tester, {required int count, required int featured, required int viewed}) => _pump(
      tester,
      const HomeScreen(),
      buildServices(
        users: FakeUserRepository(
            profile: studentProfile.copyWith(recentlyViewed: [for (var i = 1; i <= viewed; i++) 'l$i'])),
        properties: FakePropertyRepository(listings: [
          for (var i = 1; i <= count; i++) sampleListing(id: 'l$i', title: 'Flat $i', featured: i <= featured),
        ]),
      ),
      size: const Size(500, 800),
    );

void main() {
  testWidgets('the home header collapses on scroll, leaving the search box', (tester) async {
    await _home(tester, count: 12, featured: 0, viewed: 0);
    final logo = find.byType(UniStayLogo);
    final pill = find.byType(UniversityPill);
    final search = find.byType(SearchBox);
    final below = tester.getTopLeft(search).dy;
    expect(logo.hitTestable(), findsOneWidget);
    expect(pill.hitTestable(), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await _frames(tester);

    expect(logo.hitTestable(), findsNothing);
    expect(pill.hitTestable(), findsNothing);
    expect(search.hitTestable(), findsOneWidget);
    // It moved up into the logo's place, and stays there.
    final pinned = tester.getTopLeft(search).dy;
    expect(pinned, lessThan(below));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await _frames(tester);
    expect(tester.getTopLeft(search).dy, pinned);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await _frames(tester);
    expect(logo.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a sideways section with one listing is hidden', (tester) async {
    await _home(tester, count: 3, featured: 1, viewed: 1);

    expect(find.text(_l.homeFeatured), findsNothing);
    expect(find.byType(FeaturedPropertyCard), findsNothing);
    expect(find.text(_l.homeContinueLooking), findsNothing);
    expect(find.byType(CompactPropertyCard), findsNothing);
  });

  testWidgets('a sideways section with two listings shows', (tester) async {
    await _home(tester, count: 3, featured: 2, viewed: 2);

    final page = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text(_l.homeContinueLooking), 200, scrollable: page);
    expect(find.byType(CompactPropertyCard), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text(_l.homeFeatured), 200, scrollable: page);
    expect(find.byType(FeaturedPropertyCard), findsNWidgets(2));
  });

  testWidgets('the listing page shows every amenity, labelled beds and rooms and a landlord card', (tester) async {
    final listing = Property.fromMap('l1', {
      ...sampleListing(id: 'l1').toMap(),
      'landlordId': 'landlord-1',
      'amenities': [for (final a in Catalog.amenities) a.id],
    });
    await _pump(
      tester,
      const PropertyDetailsScreen(propertyId: 'l1'),
      buildServices(
        users: FakeUserRepository(profile: studentProfile),
        properties: FakePropertyRepository(listings: [listing], phones: const {'l1': '0100000001'}),
      ),
      size: const Size(360, 3000),
    );

    expect(Catalog.amenities.length, greaterThan(5));
    for (final a in Catalog.amenities) {
      expect(find.text(amenityLabel(_l, a.id, short: true)), findsOneWidget, reason: a.id);
    }
    expect(find.text(_l.detailAvailableBeds), findsOneWidget);
    expect(find.text(_l.detailBedsCount(2)), findsOneWidget);
    expect(find.text(_l.detailRooms), findsOneWidget);
    expect(find.text(_l.detailRoomsCount(3)), findsOneWidget);
    // The heading over the card (the sample landlord's name is the same word).
    expect(find.text(_l.detailLandlordHeading), findsWidgets);
    final card = find.byKey(const Key('landlord-card'));
    expect(find.descendant(of: card, matching: find.text('Landlord')), findsWidgets);
    expect(find.descendant(of: card, matching: find.byTooltip(_l.detailCallLandlord('Landlord'))), findsOneWidget);
  });

  testWidgets('the facilities are compact chips, several to a line', (tester) async {
    await _pump(tester, const FiltersScreen(), buildServices(users: FakeUserRepository(profile: studentProfile)),
        size: const Size(500, 3000));
    final chips = [for (final a in Catalog.amenities) find.byKey(Key('facility-${a.id}'))];

    for (final chip in chips) {
      expect(tester.getSize(chip).height, 48);
    }
    expect(find.byType(GridView), findsNothing);
    expect(tester.getTopLeft(chips[1]).dy, tester.getTopLeft(chips[0]).dy);

    await tester.tap(chips.first);
    await tester.pump();
    final search = tester.element(find.byType(FiltersScreen)).read<SearchCubit>();
    expect(search.state.filters.amenities, [Catalog.amenities.first.id]);
    expect(tester.widget<ChoicePill>(chips.first).selected, isTrue);
  });

  group('what cannot be read is not shown as empty', () {
    UniStayServices failing(_Failing properties) => buildServices(
          users: FakeUserRepository(profile: studentProfile.copyWith(favorites: ['l1'])),
          properties: properties,
        );

    Future<void> retry(WidgetTester tester, _Failing properties) async {
      properties.failing.clear();
      await tester.tap(find.descendant(of: find.byType(ErrorState), matching: find.byType(SmallButton)));
      await _frames(tester);
      expect(find.byType(ErrorState), findsNothing);
    }

    testWidgets('saved listings', (tester) async {
      final properties = _Failing({'byIds'});
      await _pump(tester, const SavedScreen(), failing(properties));

      expect(find.text(_l.savedLoadFailed), findsOneWidget);
      expect(find.text(_l.savedEmpty), findsNothing);
      await retry(tester, properties);
      expect(find.text('Flat 1'), findsOneWidget);
    });

    testWidgets('search results, which give no count either', (tester) async {
      final properties = _Failing({'search'});
      await _pump(tester, const SearchScreen(), failing(properties));

      expect(find.text(_l.searchLoadFailed), findsOneWidget);
      expect(find.text(_l.searchNoResults), findsNothing);
      expect(find.text(_l.searchFound(0)), findsNothing);
      await retry(tester, properties);
      expect(find.text(_l.searchFound(1)), findsOneWidget);
    });

    testWidgets('the home feed', (tester) async {
      final properties = _Failing({'search'});
      await _pump(tester, const HomeScreen(), failing(properties));

      expect(find.text(_l.homeLoadFailed), findsOneWidget);
      expect(find.text(_l.homeNoListings), findsNothing);
      await retry(tester, properties);
      expect(find.text('Flat 1'), findsWidgets);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a listing, which is not called gone', (tester) async {
      final properties = _Failing({'watchById'});
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'l1'), failing(properties));

      expect(find.text(_l.listingLoadFailed), findsOneWidget);
      expect(find.text(_l.listingNoLongerAvailable), findsNothing);
      await retry(tester, properties);
      expect(find.text('Flat 1'), findsOneWidget);
    });
  });
}
