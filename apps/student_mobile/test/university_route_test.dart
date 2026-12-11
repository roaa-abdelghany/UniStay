// The line from a university to a chosen room, on the map and on the listing page: drawn, redrawn and
// removed, with the numbers the cards and pages show.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/map_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

const _october = '6th of October University';
const _msa = 'MSA University, October';
const _cairo = 'Cairo University, Giza';

Property _listing(String id, String title, {double? lat, double? lng}) {
  final base = sampleListing(id: id, title: title, lat: lat, lng: lng);
  return Property.fromMap(
      id, {...base.toMap(), 'distanceKm': Property.distanceFor(_october, lat, lng) ?? 0.6, 'lat': lat, 'lng': lng});
}

final _near = _listing('near', 'Near Flat', lat: 29.9830, lng: 30.9520);
final _other = _listing('other', 'Other Flat', lat: 29.9690, lng: 30.9400);
final _unpinned = _listing('unpinned', 'Unpinned Flat');

/// Routes answered when the test says.
class _Routes implements RouteRepository {
  final asked = <String>[];
  final answers = <String, Completer<StreetRoute?>>{};

  @override
  StreetRoute? known(Property property, String university) => null;

  @override
  Future<StreetRoute?> walking(Property property, String university) {
    asked.add(property.id);
    return (answers[property.id] ??= Completer<StreetRoute?>()).future;
  }
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester, [int count = 3]) async {
  for (var i = 0; i < count; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Everything that moves has had its time.
Future<void> _settle(WidgetTester tester) => _frames(tester, 8);

Future<SearchCubit> _pump(
  WidgetTester tester,
  Widget screen, {
  List<Property>? listings,
  UserProfile me = studentProfile,
  Size size = const Size(800, 1400),
  double textScale = 0.8,
  Locale locale = const Locale('en'),
  bool still = false,
  bool dark = false,
  RouteRepository? routes,
}) async {
  // The map's tile cache asks for a folder; leaving the question open keeps tiles out of the test.
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(paths, (_) => Completer<Object?>().future);
  addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = buildServices(
    users: FakeUserRepository(profile: me),
    properties: FakePropertyRepository(listings: listings ?? [_near, _other]),
    chat: FakeChatRepository(),
    routes: routes,
  );
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final search = SearchCubit();
  addTearDown(() async {
    await session.close();
    await search.close();
  });
  auth.emitUid(me.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider(create: (_) => CompareCubit()),
          BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => HomeFeedCubit(session: session, properties: services.properties)),
          BlocProvider(create: (_) => SearchResultsCubit(search: search, properties: services.properties)),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: still),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ),
  );
  await _frames(tester);
  return search;
}

UniMap _map(WidgetTester tester) => tester.widget<UniMap>(find.byType(UniMap));

UniRoutePainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(const Key('uni-route-line'))).painter! as UniRoutePainter;

final _line = find.byKey(const Key('uni-route-line'));

String _textIn(WidgetTester tester, String key) => tester
    .widget<Text>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)))
    .data!;

/// The pin of the listing titled [title].
Finder _pin(String title) => find.descendant(
    of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == title),
    matching: find.byType(PriceTagPin));

Future<void> _choose(WidgetTester tester, String title) async {
  // Pins outside the view are not built: look from far enough to see them all, as a user would.
  if (_pin(title).evaluate().isEmpty) {
    _map(tester).controller!.move(29.977, 30.948, 13);
    await tester.pump();
  }
  tester
      .widget<GestureDetector>(find.ancestor(of: _pin(title), matching: find.byType(GestureDetector)).first)
      .onTap!();
  await tester.pump();
}

/// The distance and walking time shown are those of the shared helpers for [p] and [campus].
void _expectNumbers(WidgetTester tester, Property p, String campus) {
  final km = p.distanceTo(campus)!;
  expect(_textIn(tester, 'route-distance'), _l.routeAboutKm(formatKm(km)));
  expect(_textIn(tester, 'route-walk'), walkingTimeText(_l, km) ?? _l.routeTooFar);
  expect(_textIn(tester, 'uni-route-badge'), distanceText(_l, km));
  // What a card measured from that campus says.
  final card = listingDistanceText(_l, p, campus: campus);
  expect(card, startsWith('${formatKm(km)} km'));
  if (walkingTimeText(_l, km) case final walk?) expect(card, endsWith(walk));
}

void main() {
  group('along streets', () {
    final streets = StreetRoute(
      points: [Catalog.locationOf(_october)!, (lat: 29.9800, lng: 30.9480), (lat: 29.9830, lng: 30.9520)],
      meters: 1330,
    );

    testWidgets('the line waits for the way, then follows it with its distance and time', (tester) async {
      final routes = _Routes();
      await _pump(tester, const MapScreen(), routes: routes);
      expect(routes.asked, isEmpty, reason: 'a suggested listing is not looked up');

      await _choose(tester, 'Near Flat');
      await _frames(tester);
      expect(routes.asked, ['near']);
      expect(_line, findsNothing, reason: 'no straight line first');
      expect(find.text(_l.routeFinding), findsOneWidget);

      routes.answers['near']!.complete(streets);
      await _settle(tester);
      expect(_map(tester).route!.path, streets.points);
      expect(_painter(tester).via, hasLength(3));
      expect(_textIn(tester, 'route-distance'), _l.routeAboutKm(formatKm(1.33)));
      expect(_textIn(tester, 'route-walk'), _l.walkAbout(17));
      expect(find.text(_l.routeStreetNote), findsOneWidget);
      expect(find.text(_l.routeDirectNote), findsNothing);
      expect(find.byKey(const Key('route-fix-map')), findsOneWidget);
    });

    testWidgets('without a way the direct line is drawn and said to be one', (tester) async {
      final routes = _Routes();
      await _pump(tester, const MapScreen(), routes: routes);
      await _choose(tester, 'Near Flat');
      routes.answers['near']!.complete(null);
      await _settle(tester);

      expect(_map(tester).route!.path, isEmpty);
      expect(find.text(_l.routeDirectNote), findsOneWidget);
      expect(find.byKey(const Key('route-fix-map')), findsNothing);
      _expectNumbers(tester, _near, _october);
    });

    testWidgets('an answer for a listing no longer chosen draws nothing', (tester) async {
      final routes = _Routes();
      await _pump(tester, const MapScreen(), routes: routes);
      await _choose(tester, 'Near Flat');
      await _choose(tester, 'Other Flat');
      await _frames(tester);
      routes.answers['near']!.complete(streets);
      await _settle(tester);

      expect(_line, findsNothing);
      expect(find.text(_l.routeFinding), findsOneWidget);
    });
  });

  group('the map', () {
    testWidgets('draws no line until a listing is chosen, then draws it from the university', (tester) async {
      await _pump(tester, const MapScreen());
      expect(_line, findsNothing);
      expect(_map(tester).route, isNull);

      await _choose(tester, 'Near Flat');
      final route = _map(tester).route!;
      expect(route.from, Catalog.locationOf(_october));
      expect(route.to, (lat: _near.lat!, lng: _near.lng!));

      await tester.pump(const Duration(milliseconds: 300));
      final partly = _painter(tester).progress;
      expect(partly, greaterThan(0));
      expect(partly, lessThan(1));
      // The numbers count up with it.
      final km = _near.distanceTo(_october)!;
      expect(_textIn(tester, 'route-distance'), isNot(_l.routeAboutKm(formatKm(km))));

      await tester.pump(const Duration(milliseconds: 500));
      expect(_painter(tester).progress, 1);
      // Then the pulse at the room.
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).pulse, greaterThan(0));

      await _settle(tester);
      _expectNumbers(tester, _near, _october);
      expect(find.byKey(const Key('uni-route-start')), findsOneWidget);
      expect(find.text(_l.routeDirectNote), findsOneWidget);
      expect(find.text(_l.routeFrom(universityLabel(_l, _october))), findsOneWidget);
    });

    testWidgets('both ends come into view between the controls and the card', (tester) async {
      await _pump(tester, const MapScreen(), size: const Size(400, 900));
      await _choose(tester, 'Other Flat');
      await _settle(tester);

      final card = tester.getRect(find.byKey(const Key('map-preview')));
      final controls = tester.getRect(find.byType(TextField));
      final ends = _painter(tester).ends;
      for (final end in [ends.from, ends.to]) {
        expect(end.dx, inInclusiveRange(0, 400));
        expect(end.dy, greaterThan(controls.bottom));
        expect(end.dy, lessThan(card.top));
      }
    });

    testWidgets('the camera leaves a user who touches the map alone', (tester) async {
      await _pump(tester, const MapScreen(), size: const Size(400, 900));
      await _choose(tester, 'Near Flat');
      final start = _map(tester).controller!.map.camera.center;
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // On its way.
      expect(_map(tester).controller!.map.camera.center, isNot(start));

      // A finger on an empty part of the map while the camera is on its way.
      final finger = await tester.startGesture(const Offset(20, 330));
      final camera = _map(tester).controller!.map.camera;
      final held = (camera.center, camera.zoom);
      // Short of a long press, which the map would not pan after.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));
      final later = _map(tester).controller!.map.camera;
      expect((later.center, later.zoom), held);

      for (var i = 0; i < 5; i++) {
        await finger.moveBy(const Offset(20, 14));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await _settle(tester);
      final panned = _map(tester).controller!.map.camera.center;
      expect(panned, isNot(held.$1));
      // Nothing pulls it back.
      await _settle(tester);
      expect(_map(tester).controller!.map.camera.center, panned);
    });

    testWidgets('choosing another room replaces the line', (tester) async {
      await _pump(tester, const MapScreen());
      await _choose(tester, 'Near Flat');
      await _settle(tester);

      await _choose(tester, 'Other Flat');
      await tester.pump(const Duration(milliseconds: 100));
      // The old one fades while the new one draws.
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<UniRoutePainter>()
          .toList();
      expect(painters, hasLength(2));
      expect(painters.first.opacity, lessThan(1));
      expect(_painter(tester).progress, lessThan(1));

      await _settle(tester);
      expect(_map(tester).route!.to, (lat: _other.lat!, lng: _other.lng!));
      expect(
          tester
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .where((c) => c.painter is UniRoutePainter),
          hasLength(1));
      _expectNumbers(tester, _other, _october);
    });

    testWidgets('another university redraws it, even when the search no longer lists the room', (tester) async {
      final search = await _pump(tester, const MapScreen());
      await _choose(tester, 'Near Flat');
      await _settle(tester);

      search.updateFilters((f) => f.copyWith(distanceFrom: _msa));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_map(tester).route!.from, Catalog.locationOf(_msa));
      expect(_painter(tester).progress, lessThan(1));
      await _settle(tester);
      _expectNumbers(tester, _near, _msa);

      // Chosen as a filter, which these listings are not listed for.
      search.updateFilters((f) => withUniversity(f, _cairo));
      await _settle(tester);
      expect(_map(tester).route!.from, Catalog.locationOf(_cairo));
      expect(_map(tester).route!.to, (lat: _near.lat!, lng: _near.lng!));
      _expectNumbers(tester, _near, _cairo);
    });

    testWidgets('a room too far to walk to has a distance and no walking time', (tester) async {
      final search = await _pump(tester, const MapScreen(focusId: 'near'));
      search.updateFilters((f) => f.copyWith(distanceFrom: _cairo));
      await _settle(tester);

      expect(shownWalkingMinutes(_near.distanceTo(_cairo)!), isNull);
      expect(_textIn(tester, 'route-walk'), _l.routeTooFar);
      expect(_textIn(tester, 'uni-route-badge'), isNot(contains('walk')));
      _expectNumbers(tester, _near, _cairo);
    });

    testWidgets('a student without a university is measured from the listing\'s own', (tester) async {
      await _pump(tester, const MapScreen(focusId: 'near'), me: studentProfile.copyWith(university: ''));
      await _settle(tester);
      expect(_map(tester).route!.from, Catalog.locationOf(_near.university));
    });

    testWidgets('closing the card, or tapping the map, removes the line', (tester) async {
      await _pump(tester, const MapScreen(focusId: 'near'));
      await _settle(tester);
      expect(_line, findsOneWidget);

      await tester.tap(find.byTooltip(_l.routeClose));
      await _settle(tester);
      expect(_map(tester).route, isNull);
      expect(_line, findsNothing);
      expect(find.byKey(const Key('uni-route-start')), findsNothing);
      expect(find.byKey(const Key('uni-route-badge')), findsNothing);
      expect(find.byKey(const Key('map-preview')), findsNothing);

      await _choose(tester, 'Other Flat');
      await _settle(tester);
      expect(_line, findsOneWidget);
      await tester.tapAt(const Offset(30, 500));
      // The map waits to see whether a second tap follows.
      await _settle(tester);
      expect(_line, findsNothing);
    });

    testWidgets('a suggested card offers the line', (tester) async {
      await _pump(tester, const MapScreen());
      expect(find.byKey(const Key('map-preview')), findsOneWidget);
      expect(find.byKey(const Key('route-distance')), findsNothing);

      await tester.tap(find.text(_l.routeShow));
      await _settle(tester);
      expect(_line, findsOneWidget);
      _expectNumbers(tester, _near, _october);
    });

    testWidgets('a listing without a pin has no line and says why', (tester) async {
      await _pump(tester, const MapScreen(focusId: 'unpinned'), listings: [_unpinned, _near]);
      await _settle(tester);

      expect(_map(tester).route, isNull);
      expect(_line, findsNothing);
      expect(find.text('Unpinned Flat'), findsOneWidget);
      expect(find.text(_l.routeNoPin), findsOneWidget);
      expect(find.text(listingDistanceText(_l, _unpinned, campus: _october)), findsOneWidget);
    });

    testWidgets('with reduced motion the line and numbers are there at once', (tester) async {
      await _pump(tester, const MapScreen(), still: true);
      await _choose(tester, 'Near Flat');
      await tester.pump();

      expect(_painter(tester).progress, 1);
      expect(_painter(tester).pulse, 0);
      final km = _near.distanceTo(_october)!;
      expect(_textIn(tester, 'route-distance'), _l.routeAboutKm(formatKm(km)));
      await tester.pump();
      await tester.pump();
      _expectNumbers(tester, _near, _october);
      expect(tester.hasRunningAnimations, isFalse);

      await tester.tap(find.byTooltip(_l.routeClose));
      await tester.pump();
      expect(_line, findsNothing);
    });

    testWidgets('screen readers hear the whole of it', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, const MapScreen(focusId: 'near'));
      // Said in full from the first frame of the drawing.
      await tester.pump(const Duration(milliseconds: 100));
      final km = _near.distanceTo(_october)!;
      expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(_l.routeSemantics(universityLabel(_l, _october), 'Near Flat',
              formatKm(km), walkingTimeText(_l, km)!)).replaceAll('Near Flat', '.*Near Flat.*'))),
          findsOneWidget);
      await _settle(tester);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    for (final (locale, dark) in [(const Locale('en'), false), (const Locale('ar'), true)]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('fits 360 px (${locale.languageCode}, text x$scale)', (tester) async {
          await _pump(tester, const MapScreen(focusId: 'near'),
              size: const Size(360, 740), textScale: scale, locale: locale, dark: dark);
          await _settle(tester);

          expect(tester.takeException(), isNull);
          expect(_line, findsOneWidget);
          final l = lookupAppLocalizations(locale);
          expect(find.text(l.routeDirectNote), findsOneWidget);
          // The card leaves room for the map.
          expect(tester.getSize(find.byKey(const Key('map-preview'))).height, lessThan(740 * 0.6));
        });
      }
    }
  });

  group('the listing page', () {
    testWidgets('draws the same line once its map is scrolled to', (tester) async {
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'near'), size: const Size(420, 640));
      await _settle(tester);
      // Below the fold: not drawn yet.
      expect(_map(tester).route, isNull);

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pump();
      await tester.scrollUntilVisible(find.byKey(const Key('route-walk')), 100,
          scrollable: find.byType(Scrollable).first);
      await _settle(tester);

      final route = _map(tester).route!;
      expect(route.from, Catalog.locationOf(_october));
      expect(route.to, (lat: _near.lat!, lng: _near.lng!));
      expect(_painter(tester).progress, 1);
      _expectNumbers(tester, _near, _october);
      // Both ends are on the small map.
      final size = tester.getSize(find.byType(UniMap));
      for (final end in [_painter(tester).ends.from, _painter(tester).ends.to]) {
        expect(end.dx, inInclusiveRange(0, size.width));
        expect(end.dy, inInclusiveRange(0, size.height));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('follows the university chosen', (tester) async {
      final search = await _pump(tester, const PropertyDetailsScreen(propertyId: 'near'));
      await _settle(tester);
      _expectNumbers(tester, _near, _october);

      search.updateFilters((f) => f.copyWith(distanceFrom: _msa));
      await _settle(tester);
      expect(_map(tester).route!.from, Catalog.locationOf(_msa));
      _expectNumbers(tester, _near, _msa);
    });

    testWidgets('without a pin it says why there is no line', (tester) async {
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'unpinned'), listings: [_unpinned]);
      await _settle(tester);

      expect(find.byType(UniMap), findsNothing);
      expect(find.text(_l.detailLocation), findsOneWidget);
      expect(find.text(_l.detailOpenMap), findsNothing);
      expect(find.text(_l.routeNoPin), findsOneWidget);
    });
  });
}
