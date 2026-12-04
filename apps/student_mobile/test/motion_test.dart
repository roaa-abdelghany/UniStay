// The photo that moves from a card to the details page, the fade between tabs and the skeletons
// shown while the home and search screens load. All of it holds still with reduced motion.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/screens/search_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/motion.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:student_mobile/widgets/skeletons.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

/// Three listings. `Flat 1` is featured, near the campus, saved and viewed, so it shows in several
/// places at once. `Flat 2` is featured and viewed too: a sideways row needs two listings to show.
List<Property> _listings() => [
      for (var i = 1; i <= 3; i++) sampleListing(id: 'l$i', title: 'Flat $i', featured: i <= 2),
    ];

/// A profile that changes when it is written, as Firestore's does.
class _Users extends FakeUserRepository {
  _Users(this.current);

  UserProfile current;
  final _changes = StreamController<UserProfile?>.broadcast();

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<void> saveHistory(String uid, {List<String>? recentlyViewed, List<String>? recentSearches}) async {
    current = current.copyWith(recentlyViewed: recentlyViewed, recentSearches: recentSearches);
    _changes.add(current);
  }
}

/// Answers only when the test says so.
class _Slow extends FakePropertyRepository {
  _Slow() : super(listings: _listings());

  final gate = Completer<void>();
  final live = StreamController<Property?>.broadcast();

  @override
  Future<List<Property>> featured({int limit = 10}) async {
    await gate.future;
    return super.featured(limit: limit);
  }

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async {
    await gate.future;
    return super.search(filters, text, cursor: cursor, limit: limit);
  }
}

/// The live listing is held back until the test sends it.
class _SlowListing extends FakePropertyRepository {
  _SlowListing() : super(listings: _listings());

  final live = StreamController<Property?>.broadcast();

  @override
  Stream<Property?> watchById(String id) => live.stream;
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

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// The student app, signed in, on its home tab.
Future<GoRouter> _app(WidgetTester tester, {PropertyRepository? properties, bool settle = true}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's.
  tester.platformDispatcher.textScaleFactorTestValue = 0.6;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final services = buildServices(
    users: _Users(studentProfile.copyWith(favorites: ['l1'], recentlyViewed: ['l1', 'l2'])),
    properties: properties ?? FakePropertyRepository(listings: _listings()),
    notifications: _Notifications(),
  );
  final auth = services.auth as FakeAuthRepository;
  late GoRouter router;
  await tester.pumpWidget(UniStayAppRoot(
    services: services,
    role: UserRole.student,
    title: 'UniStay',
    routerBuilder: (session) => router = buildStudentRouter(session),
    extraProviders: (session, s) => [
      BlocProvider<HomeFeedCubit>(create: (_) => HomeFeedCubit(session: session, properties: s.properties)),
      BlocProvider<StudentBookingsCubit>(create: (_) => StudentBookingsCubit(session: session, bookings: s.bookings)),
      BlocProvider<SearchCubit>(create: (_) => SearchCubit(session: session, local: s.local)),
      BlocProvider<SearchResultsCubit>(
          create: (ctx) => SearchResultsCubit(search: ctx.read<SearchCubit>(), properties: s.properties)),
      BlocProvider<CompareCubit>(create: (_) => CompareCubit(session: session, local: s.local)),
      BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
    ],
  ));
  auth.emitUid(studentProfile.id);
  if (settle) {
    await _frames(tester);
  } else {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  return router;
}

/// `Flat 1` on the card of type [card] that is on screen.
Finder _on(Type card) => find.descendant(of: find.byType(card), matching: find.text('Flat 1'));

/// The moving photo, while there is one.
final _flight = find.byKey(ListingHero.flightKey);

/// A frame to start the page change, and one in the middle of it.
Future<void> _midway(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Opens `Flat 1` from [card] and comes back, checking whether its photo moved each way.
Future<void> _thereAndBack(WidgetTester tester, Finder card, PhotoPlace place, {bool moves = true}) async {
  final moving = moves ? findsOneWidget : findsNothing;
  expect(card, findsOneWidget, reason: place.name);

  await tester.tap(card);
  await _midway(tester);
  expect(tester.takeException(), isNull, reason: place.name);
  expect(_flight, moving, reason: 'to the details page from ${place.name}');
  await _frames(tester);
  expect(find.byType(PropertyDetailsScreen), findsOneWidget);
  final photo = find.descendant(of: find.byType(PropertyDetailsScreen), matching: find.byType(Hero));
  expect(tester.widget<Hero>(photo).tag, listingPhotoTag(place, 'l1'));

  await tester.tap(find.byTooltip(_l.commonBack));
  await _midway(tester);
  expect(tester.takeException(), isNull, reason: place.name);
  expect(_flight, moving, reason: 'back to ${place.name}');
  await _frames(tester);
  expect(find.byType(PropertyDetailsScreen), findsNothing);
  expect(_flight, findsNothing);
}

/// The fade over the tabs.
double _tabOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
        find.ancestor(of: find.byType(StatefulNavigationShell), matching: find.byType(FadeTransition)).first)
    .opacity
    .value;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the photo moves from a card to the details page and back', () {
    for (final reduceMotion in [false, true]) {
      testWidgets(reduceMotion ? 'not with reduced motion' : 'from every place, with one listing in all of them',
          (tester) async {
        if (reduceMotion) _reduceMotion(tester);
        final router = await _app(tester);
        // The other tabs stay mounted behind the home screen, with the same listing on them.
        for (final tab in [StudentRoutes.search, StudentRoutes.saved, StudentRoutes.home]) {
          router.go(tab);
          await _frames(tester);
        }
        final moves = !reduceMotion;
        // Only the front card of the deck can be tapped: leave Flat 1 alone in it.
        tester.element(find.byType(HomeScreen)).read<NotInterestedCubit>()
          ..hide('l2')
          ..hide('l3');
        await _frames(tester);

        for (final (card, place) in [
          (_on(RecommendationsSection), PhotoPlace.recommended),
          (_on(CompactPropertyCard), PhotoPlace.recent),
          (_on(FeaturedPropertyCard), PhotoPlace.featured),
          (_on(PropertyRowCard), PhotoPlace.nearest),
        ]) {
          await _thereAndBack(tester, card, place, moves: moves);
        }

        router.go(StudentRoutes.search);
        await _frames(tester);
        await _thereAndBack(tester, _on(PropertyLargeCard), PhotoPlace.search, moves: moves);

        router.go(StudentRoutes.saved);
        await _frames(tester);
        await _thereAndBack(tester, _on(PropertyRowCard), PhotoPlace.saved, moves: moves);

        unawaited(router.push(StudentRoutes.recentlyViewed));
        await _frames(tester);
        await _thereAndBack(tester, find.text('Flat 1').hitTestable(), PhotoPlace.viewed, moves: moves);
      });
    }

    testWidgets('nothing flies to a tab that is not shown', (tester) async {
      final router = await _app(tester);
      await tester.tap(_on(PropertyRowCard));
      await _frames(tester);

      router.go(StudentRoutes.saved);
      await _midway(tester);

      expect(_flight, findsNothing);
      expect(tester.takeException(), isNull);
      await _frames(tester);
    });

    testWidgets('the page shows the card\'s copy until the live listing arrives', (tester) async {
      final properties = _SlowListing();
      await _app(tester, properties: properties);
      await tester.tap(_on(PropertyRowCard));
      await _frames(tester);
      Finder onPage(Finder what) => find.descendant(of: find.byType(PropertyDetailsScreen), matching: what);

      expect(onPage(find.text('Flat 1')), findsOneWidget);
      expect(onPage(find.byType(CircularProgressIndicator)), findsNothing);

      properties.live.add(sampleListing(id: 'l1', title: 'Flat 1, repainted'));
      await _frames(tester);
      expect(onPage(find.text('Flat 1, repainted')), findsOneWidget);

      // Deleted meanwhile.
      properties.live.add(null);
      await _frames(tester);
      expect(onPage(find.text(_l.listingNoLongerAvailable)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('tabs', () {
    for (final reduceMotion in [false, true]) {
      testWidgets(reduceMotion ? 'change at once with reduced motion' : 'fade in, and keep their state',
          (tester) async {
        if (reduceMotion) _reduceMotion(tester);
        await _app(tester);
        final home = tester.state(find.byType(HomeScreen));
        expect(_tabOpacity(tester), 1);

        await tester.tap(find.text(_l.navSearch));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        expect(_tabOpacity(tester), reduceMotion ? 1 : inExclusiveRange(0, 1));
        await tester.pump(const Duration(milliseconds: 200));
        expect(_tabOpacity(tester), 1);
        await _frames(tester);
        expect(find.byType(SearchScreen), findsOneWidget);

        await tester.tap(find.text(_l.navHome));
        await _frames(tester);
        expect(tester.state(find.byType(HomeScreen)), same(home));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('while loading, at 360px', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final reduceMotion in [false, true]) {
        for (final (name, skeleton) in [('home', const HomeSkeleton()), ('search', const SearchSkeleton())]) {
          final motion = reduceMotion ? 'still' : 'pulsing';

          testWidgets('the $name skeleton fits and is $motion (${locale.languageCode})', (tester) async {
            tester.view.physicalSize = const Size(360, 640);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            if (reduceMotion) _reduceMotion(tester);
            final semantics = tester.ensureSemantics();
            await tester.pumpWidget(MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: locale,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(3)),
                child: child!,
              ),
              home: Scaffold(body: skeleton),
            ));
            await tester.pump(const Duration(milliseconds: 450));

            expect(tester.takeException(), isNull);
            expect(find.bySemanticsLabel(lookupAppLocalizations(locale).commonLoadingDots), findsOneWidget);
            expect(tester.hasRunningAnimations, !reduceMotion);
            final fade = find.descendant(of: find.byType(skeleton.runtimeType), matching: find.byType(FadeTransition));
            expect(tester.widget<FadeTransition>(fade).opacity.value, reduceMotion ? 1 : lessThan(1));
            for (final element in find.byType(SkeletonBlock).evaluate()) {
              final rect = tester.getRect(find.byWidget(element.widget).first);
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(360));
            }
            semantics.dispose();
          });
        }
      }
    }

    testWidgets('the home and search screens show their skeletons, then the listings', (tester) async {
      final properties = _Slow();
      final router = await _app(tester, properties: properties, settle: false);

      expect(find.byType(HomeSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      router.go(StudentRoutes.search);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SearchSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      properties.gate.complete();
      await _frames(tester);
      expect(find.byType(SearchSkeleton), findsNothing);
      expect(find.byType(PropertyLargeCard), findsNWidgets(3));

      router.go(StudentRoutes.home);
      await _frames(tester);
      expect(find.byType(HomeSkeleton), findsNothing);
      expect(frontCard, findsOneWidget);
    });
  });
}
