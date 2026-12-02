// A listing hidden from students (its landlord is suspended or their approval was withdrawn): it
// leaves every list they browse, and where it stays (saved, history, its pages) it is marked not
// available, with no way to book it, call or start a chat about it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/map_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/screens/saved_screens.dart';
import 'package:student_mobile/screens/search_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

const _gone = 'Suspended Flat';
const _open = 'Open Flat';
const _ids = ['gone', 'good'];

/// A hidden listing and a shown one, both featured. [onMap] gives them positions. [more] adds a
/// second shown one, so that the sideways rows still have enough to show.
List<Property> _listings({bool hidden = true, bool onMap = false, bool more = false}) => [
      if (more) sampleListing(id: 'more', title: 'Second Flat', featured: true),
      sampleListing(
              id: 'gone',
              landlordId: 'landlord-gone',
              title: _gone,
              featured: true,
              lat: onMap ? 29.9771 : null,
              lng: onMap ? 30.9481 : null)
          .copyWith(hidden: hidden),
      sampleListing(
          id: 'good', title: _open, featured: true, lat: onMap ? 29.9769 : null, lng: onMap ? 30.9479 : null),
    ];

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A student who saved and viewed both listings and has visited both, so may read their numbers.
UniStayServices _services({
  bool hidden = true,
  bool onMap = false,
  List<String> favorites = _ids,
  List<String> viewed = const [],
  FakeBookingRepository? bookings,
  bool more = false,
}) =>
    buildServices(
      users: FakeUserRepository(profile: studentProfile.copyWith(favorites: favorites, recentlyViewed: viewed)),
      properties: FakePropertyRepository(
          listings: _listings(hidden: hidden, onMap: onMap, more: more),
          phones: const {'gone': '0100000001', 'good': '0100000002'}),
      bookings: bookings,
      chat: FakeChatRepository(),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<CompareCubit> _pump(
  WidgetTester tester,
  Widget screen,
  UniStayServices services, {
  double textScale = 1,
  Size size = const Size(800, 2400),
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final search = SearchCubit();
  final compare = CompareCubit();
  addTearDown(() async {
    await session.close();
    await search.close();
    await compare.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider<CompareCubit>.value(value: compare),
          BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => HomeFeedCubit(session: session, properties: services.properties)),
          BlocProvider(create: (_) => SearchResultsCubit(search: search, properties: services.properties)),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ),
  );
  await _settle(tester);
  return compare;
}

/// Lets a toast's dismiss timer run out.
Future<void> _dismissToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
}

void main() {
  group('browsing leaves a hidden listing out', () {
    testWidgets('home: recommendations, continue looking, featured and nearest', (tester) async {
      await _pump(tester, const HomeScreen(),
          _services(favorites: const [], viewed: [..._ids, 'more'], more: true));

      expect(find.text(_gone), findsNothing);
      // Recommended, viewed last, featured and among the nearest.
      expect(find.text(_open), findsNWidgets(4));
      expect(find.text(_l.homeContinueLooking), findsOneWidget);
    });

    testWidgets('home shows it again once it is no longer hidden', (tester) async {
      await _pump(tester, const HomeScreen(), _services(hidden: false, favorites: const [], viewed: _ids));

      expect(find.text(_gone), findsNWidgets(4));
    });

    testWidgets('search results and their count', (tester) async {
      await _pump(tester, const SearchScreen(), _services());

      expect(find.text(_open), findsOneWidget);
      expect(find.text(_gone), findsNothing);
      expect(find.text(_l.searchFound(1)), findsOneWidget);
    });

    testWidgets('map pins and preview, even when a link focuses the hidden listing', (tester) async {
      // The map's tile cache asks for a folder; leaving the question open keeps tiles out of the test.
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) => Completer<Object?>().future);
      addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
      // The test font is far wider than the app's, so the text is scaled down to fit the pins.
      await _pump(tester, const MapScreen(focusId: 'gone'), _services(onMap: true), textScale: 0.6);

      expect(find.byType(PriceTagPin), findsOneWidget);
      expect(find.text(_open), findsOneWidget);
      expect(find.text(_gone), findsNothing);
    });

    testWidgets('the comparison', (tester) async {
      final compare = await _pump(tester, const CompareScreen(), _services());
      compare
        ..toggle('gone')
        ..toggle('good');
      await _settle(tester);

      expect(find.text(_gone), findsNothing);
      expect(find.text(_l.compareNeedTwo), findsOneWidget);
    });
  });

  group('where it stays, it is marked', () {
    testWidgets('saved: shown as not available, and it cannot be compared', (tester) async {
      final compare = await _pump(tester, const SavedScreen(), _services());
      // Selected before it was hidden.
      compare.toggle('gone');
      await _settle(tester);

      expect(find.text(_gone), findsOneWidget);
      expect(find.text(_l.listingNotAvailableNow), findsOneWidget);
      // Only the other card offers the comparison, and the hidden one takes none of its places.
      expect(find.text(_l.compareAdd), findsOneWidget);
      await tester.tap(find.text(_l.compareAdd));
      await _settle(tester);
      expect(compare.state, ['good']);
      expect(find.text(_l.savedCompareCount(2)), findsNothing);
    });

    testWidgets('recently viewed: shown as not available', (tester) async {
      await _pump(tester, const RecentlyViewedScreen(), _services(viewed: _ids));

      expect(find.text(_gone), findsOneWidget);
      expect(find.text(_open), findsOneWidget);
      expect(find.text(_l.listingNotAvailableNow), findsOneWidget);
    });

    testWidgets('the details page offers no booking, message or call', (tester) async {
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'gone'), _services());

      expect(find.text(_gone), findsOneWidget);
      // On the badge by the price and where the buttons would be.
      expect(find.text(_l.listingNotAvailableNow), findsNWidgets(2));
      expect(find.text(_l.listingNotAvailableNote), findsOneWidget);
      expect(find.text(_l.propertyBookVisit), findsNothing);
      expect(find.text(_l.propertyMessage), findsNothing);
      expect(find.byIcon(Icons.call_outlined), findsNothing);
      expect(find.text(_l.detailPhoneAfterVisit), findsNothing);
    });

    testWidgets('the details page of a shown listing keeps all three', (tester) async {
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'good'), _services());

      expect(find.text(_l.listingNotAvailableNow), findsNothing);
      expect(find.text(_l.propertyBookVisit), findsOneWidget);
      expect(find.text(_l.propertyMessage), findsOneWidget);
      expect(find.byIcon(Icons.call_outlined), findsOneWidget);
    });

    testWidgets('the booking form, reached by link, cannot be submitted', (tester) async {
      await _pump(tester, const BookingScreen(propertyId: 'gone'), _services());

      expect(find.text(_l.listingNotAvailableNow), findsOneWidget);
      expect(find.text(_l.bookingConfirmVisit), findsNothing);
      expect(find.byType(PrimaryButton), findsNothing);
    });

    testWidgets('a request made before stays, and rescheduling it is refused', (tester) async {
      final bookings = FakeBookingRepository(
          bookings: [sampleVisit(propertyId: 'gone', landlordId: 'landlord-gone')]);
      await _pump(tester, const MyBookingsScreen(kind: BookingKind.visit), _services(bookings: bookings));

      await tester.tap(find.text(_l.bookingReschedule));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l.rescheduleSave));
      await _settle(tester);

      expect(bookings.updated, isEmpty);
      expect(find.text(_l.failureListingHidden), findsOneWidget);
      await _dismissToast(tester);
    });

    testWidgets('in Arabic, on a narrow phone, the saved list and the details page fit', (tester) async {
      final ar = lookupAppLocalizations(const Locale('ar'));
      for (final screen in <Widget>[const SavedScreen(), const PropertyDetailsScreen(propertyId: 'gone')]) {
        await _pump(tester, screen, _services(), size: const Size(360, 1600), locale: const Locale('ar'));

        expect(find.text(ar.listingNotAvailableNow), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
