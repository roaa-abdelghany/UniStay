// A landlord the student blocked: their listings are left out of every list, and their pages
// offer no way to reach them, until the student unblocks.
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

const _block = BlockedUser(id: 'landlord-bad', name: 'Blocked Landlord', createdAt: 1);
const _hidden = 'Blocked Flat';
const _shown = 'Open Flat';
const _second = 'Second Flat';

/// A listing by the blocked landlord and one by another, both featured. [onMap] gives them
/// positions, close enough for both pins to be in view. [more] adds a second by another landlord,
/// so that the sideways rows still have enough to show.
List<Property> _listings({bool onMap = false, bool more = false}) => [
      if (more) sampleListing(id: 'more', title: _second, featured: true),
      sampleListing(
          id: 'bad',
          landlordId: 'landlord-bad',
          title: _hidden,
          featured: true,
          lat: onMap ? 29.9771 : null,
          lng: onMap ? 30.9481 : null),
      sampleListing(
          id: 'good', title: _shown, featured: true, lat: onMap ? 29.9769 : null, lng: onMap ? 30.9479 : null),
    ];

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A student with the given listings saved (both by default).
UniStayServices _services(
  FakeChatRepository chat, {
  FakeBookingRepository? bookings,
  List<String> favorites = const ['bad', 'good'],
  bool onMap = false,
  bool more = false,
}) =>
    buildServices(
      users: FakeUserRepository(profile: studentProfile.copyWith(favorites: favorites)),
      // The student has visited both, so may read their numbers.
      properties: FakePropertyRepository(
          listings: _listings(onMap: onMap, more: more),
          phones: const {'bad': '0100000001', 'good': '0100000002'}),
      bookings: bookings,
      chat: chat,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<CompareCubit> _pump(WidgetTester tester, Widget screen, UniStayServices services, {double textScale = 1}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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

Future<void> _openBlockDialog(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert_rounded));
  await tester.pumpAndSettle();
  await tester.tap(find.text(_l.detailBlockLandlord));
  await tester.pumpAndSettle();
  expect(find.text(_l.blockConfirmTitle('Landlord')), findsOneWidget);
}

void main() {
  group('lists leave out a blocked landlord', () {
    testWidgets('home: recommendations, featured and nearest, until unblocked', (tester) async {
      final chat = FakeChatRepository(blocked: [_block]);
      await _pump(tester, const HomeScreen(), _services(chat, favorites: const [], more: true));

      expect(find.text(_hidden), findsNothing);
      // The other listing is recommended, featured and among the nearest.
      expect(find.text(_shown), findsNWidgets(3));

      await chat.unblock(studentProfile.id, _block.id);
      await _settle(tester);
      expect(find.text(_hidden), findsNWidgets(3));
    });

    testWidgets('search results and their count', (tester) async {
      final chat = FakeChatRepository(blocked: [_block]);
      await _pump(tester, const SearchScreen(), _services(chat));

      expect(find.text(_shown), findsOneWidget);
      expect(find.text(_hidden), findsNothing);
      expect(find.text(_l.searchFound(1)), findsOneWidget);

      await chat.unblock(studentProfile.id, _block.id);
      await _settle(tester);
      expect(find.text(_hidden), findsOneWidget);
      expect(find.text(_l.searchFound(2)), findsOneWidget);
    });

    testWidgets('map pins and preview, even when the link focuses the blocked listing', (tester) async {
      // The map's tile cache asks for a folder; leaving the question open keeps tiles out of the test.
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) => Completer<Object?>().future);
      addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
      final chat = FakeChatRepository(blocked: [_block]);
      // The test font is far wider than the app's, so the text is scaled down to fit the pins.
      await _pump(tester, const MapScreen(focusId: 'bad'), _services(chat, onMap: true), textScale: 0.6);

      expect(find.byType(PriceTagPin), findsOneWidget);
      expect(find.text(_shown), findsOneWidget);
      expect(find.text(_hidden), findsNothing);

      await chat.unblock(studentProfile.id, _block.id);
      await _settle(tester);
      expect(find.byType(PriceTagPin), findsNWidgets(2));
      expect(find.text(_hidden), findsOneWidget);
    });

    testWidgets('saved listings', (tester) async {
      await _pump(tester, const SavedScreen(), _services(FakeChatRepository(blocked: [_block])));

      expect(find.text(_shown), findsOneWidget);
      expect(find.text(_hidden), findsNothing);
    });

    testWidgets('a hidden listing does not take a place in the comparison', (tester) async {
      final compare = await _pump(tester, const SavedScreen(), _services(FakeChatRepository(blocked: [_block])));
      // Selected before the block.
      compare.toggle('bad');

      await tester.tap(find.text(_l.compareAdd));
      await _settle(tester);

      expect(compare.state, ['good']);
    });

    testWidgets('the comparison', (tester) async {
      final compare = await _pump(tester, const CompareScreen(), _services(FakeChatRepository(blocked: [_block])));
      compare
        ..toggle('bad')
        ..toggle('good');
      await _settle(tester);

      expect(find.text(_hidden), findsNothing);
      expect(find.text(_l.compareNeedTwo), findsOneWidget);
    });
  });

  group('pages of a blocked landlord', () {
    testWidgets('the details page offers Unblock instead of booking, message and call', (tester) async {
      final chat = FakeChatRepository(blocked: [_block]);
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'bad'), _services(chat));

      expect(find.text(_hidden), findsOneWidget);
      expect(find.text(_l.detailLandlordBlocked), findsOneWidget);
      expect(find.text(_l.propertyBookVisit), findsNothing);
      expect(find.text(_l.propertyMessage), findsNothing);
      expect(find.byIcon(Icons.call_outlined), findsNothing);
      // Nothing left to block.
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);

      await tester.tap(find.text(_l.unblockAction));
      await _settle(tester);

      expect(chat.blocked, isEmpty);
      expect(find.text(_l.unblockedDone('Blocked Landlord')), findsOneWidget);
      expect(find.text(_l.detailLandlordBlocked), findsNothing);
      expect(find.text(_l.propertyBookVisit), findsOneWidget);
      expect(find.text(_l.propertyMessage), findsOneWidget);
      expect(find.byIcon(Icons.call_outlined), findsOneWidget);
      await _dismissToast(tester);
    });

    testWidgets('a block on one landlord leaves the others alone', (tester) async {
      await _pump(
          tester, const PropertyDetailsScreen(propertyId: 'good'), _services(FakeChatRepository(blocked: [_block])));

      expect(find.text(_l.detailLandlordBlocked), findsNothing);
      expect(find.text(_l.propertyMessage), findsOneWidget);
      expect(find.byIcon(Icons.call_outlined), findsOneWidget);
    });

    testWidgets('the student blocks the landlord from the overflow menu', (tester) async {
      final chat = FakeChatRepository();
      final bookings =
          FakeBookingRepository(bookings: [sampleVisit(propertyId: 'bad', landlordId: 'landlord-bad')]);
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'bad'), _services(chat, bookings: bookings));

      await _openBlockDialog(tester);
      await tester.tap(find.text(_l.blockAction));
      await _settle(tester);

      expect(chat.blocked.single.id, 'landlord-bad');
      // The app's own step: the pending request is cancelled.
      expect(bookings.updated, [('existing-1', BookingStatus.cancelled)]);
      expect(find.text(_l.detailLandlordBlocked), findsOneWidget);
      expect(find.text(_l.propertyMessage), findsNothing);
      await _dismissToast(tester);
    });

    testWidgets('declining the confirmation blocks nobody', (tester) async {
      final chat = FakeChatRepository();
      await _pump(tester, const PropertyDetailsScreen(propertyId: 'bad'), _services(chat));

      await _openBlockDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(chat.blocked, isEmpty);
      expect(find.text(_l.propertyMessage), findsOneWidget);
    });

    testWidgets('the booking form, reached by link, cannot be submitted', (tester) async {
      await _pump(tester, const BookingScreen(propertyId: 'bad'), _services(FakeChatRepository(blocked: [_block])));

      expect(find.text(_l.detailLandlordBlocked), findsOneWidget);
      expect(find.text(_l.bookingConfirmVisit), findsNothing);
      expect(find.byType(PrimaryButton), findsNothing);
    });
  });
}
