// Every main screen of the student app on a 360 px wide phone, in English and Arabic, at the usual
// and at twice the text size: nothing overflows. At the usual size, in light and dark, Flutter's
// accessibility guidelines hold: touch targets of 48 px, a name on everything that can be tapped,
// and readable contrast.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _longTitle = 'A rather long listing title near the university campus';

Property _listing(int i, {bool featured = false}) => Property.fromMap('l$i', {
      ...sampleListing(
        id: 'l$i',
        title: i == 1 ? _longTitle : 'Flat $i',
        featured: featured,
        lat: 29.9771 + i / 1000,
        lng: 30.9481,
      ).toMap(),
      'featured': featured,
      'landlordId': 'landlord-1',
      'amenities': [for (final a in Catalog.amenities) a.id],
      'description': 'A quiet and clean flat, a short walk from the campus gate.',
      'rules': ['No smoking inside the flat'],
      'nearbyServices': [
        const NearbyService(name: 'Corner pharmacy', type: NearbyServiceType.pharmacy, distance: '200 m').toMap(),
      ],
      'videoUrl': 'https://example.com/tour',
      'rating': 4.5,
      'reviewCount': 12,
    });

final _listings = [_listing(1, featured: true), _listing(2, featured: true), _listing(3)];

class _Chat extends FakeChatRepository {
  _Chat() : super(blocked: const [BlockedUser(id: 'x', name: 'Someone Blocked', createdAt: 1)]);

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const [
        Conversation(
          id: 'l1__landlord-1__student-1',
          participants: ['student-1', 'landlord-1'],
          names: {'student-1': 'Sara Adel', 'landlord-1': 'Mohamed Abdelrahman'},
          propertyId: 'l1',
          propertyTitle: _longTitle,
          lastText: 'Is the room still available next month?',
          lastSenderId: 'landlord-1',
          updatedAt: 1700000000000,
          unread: {'student-1': 2},
        ),
      ]);

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) => Stream.value(const [
        ChatMessage(
          id: 'm1',
          threadId: 'l1__landlord-1__student-1',
          propertyId: 'l1',
          propertyTitle: _longTitle,
          senderId: 'landlord-1',
          senderName: 'Mohamed Abdelrahman',
          receiverId: 'student-1',
          receiverName: 'Sara Adel',
          text: 'Please send the deposit in cash before the visit.',
          createdAt: 1700000000000,
          read: true,
        ),
      ]);

  @override
  Future<void> markThreadRead(String threadId, String uid) async {}
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const [
        AppNotification(
          id: 'n1',
          type: NotificationType.booking,
          title: 'Your booking request was accepted',
          body: 'The landlord accepted your request for the flat.',
          createdAt: 1700000000000,
          read: false,
          bookingId: 'b1',
        ),
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Verifications implements VerificationRepository {
  @override
  Stream<Verification?> watch(String userId) => Stream.value(null);

  @override
  Stream<bool> watchEnforced() => Stream.value(false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The routes of the main screens, with a name for the reports.
const _routes = [
  StudentRoutes.home,
  StudentRoutes.search,
  StudentRoutes.map,
  StudentRoutes.saved,
  SharedRoutes.messages,
  SharedRoutes.profile,
  StudentRoutes.filters,
  '/property/l1',
  '/property/l1/reviews',
  '/property/l1/book',
  StudentRoutes.compare,
  StudentRoutes.recentlyViewed,
  StudentRoutes.myBookings,
  StudentRoutes.assistant,
  SharedRoutes.notifications,
  SharedRoutes.blockedPeople,
  SharedRoutes.verification,
  SharedRoutes.help,
  SharedRoutes.legal,
  SharedRoutes.editProfile,
  SharedRoutes.chat,
];

/// The student app, signed in, on its home tab.
Future<GoRouter> _app(WidgetTester tester, {required Size size, double textScale = 1, bool arabic = false, bool dark = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // The map's tile cache asks for a folder; leaving the question open keeps tiles out of the test.
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(paths, (_) => Completer<Object?>().future);
  addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
  SharedPreferences.setMockInitialValues({});
  final services = buildServices(
    users: FakeUserRepository(
        profile: studentProfile.copyWith(
      university: '6th of October University',
      favorites: ['l1', 'l2'],
      recentlyViewed: ['l1', 'l2'],
      recentSearches: ['furnished near campus', 'studio'],
    )),
    properties: FakePropertyRepository(listings: _listings, phones: const {'l1': '0100000001'}),
    reviews: FakeReviewRepository(reviews: [sampleReview(userId: 'other', verifiedStudent: true)]),
    bookings: FakeBookingRepository(bookings: [sampleVisit(propertyId: 'l1')]),
    chat: _Chat(),
    notifications: _Notifications(),
    verifications: _Verifications(),
  );
  final auth = services.auth as FakeAuthRepository;
  late GoRouter router;
  await tester.pumpWidget(UniStayAppRoot(
    key: UniqueKey(),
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
  await _frames(tester);
  final settings = tester.element(find.byType(Navigator).first).read<SettingsCubit>();
  if (arabic != settings.state.isArabic) settings.toggleLanguage();
  if (dark != settings.state.darkMode) settings.toggleDarkMode();
  await _frames(tester);
  expect(settings.state.isArabic, arabic);
  expect(settings.state.darkMode, dark);
  return router;
}

Future<void> _open(WidgetTester tester, GoRouter router, String route) async {
  if (route == SharedRoutes.chat) {
    unawaited(router.push(route,
        extra: const ChatArgs(
          threadId: 'l1__landlord-1__student-1',
          propertyId: 'l1',
          propertyTitle: _longTitle,
          peerId: 'landlord-1',
          peerName: 'Mohamed Abdelrahman',
        )));
  } else {
    router.go(route);
  }
  await _frames(tester);
  // Something to compare, on the screen that compares.
  if (route == StudentRoutes.compare) {
    final compare = tester.element(find.byType(Navigator).first).read<CompareCubit>();
    if (compare.state.isEmpty) {
      compare
        ..toggle('l1')
        ..toggle('l2');
      await _frames(tester);
    }
  }
}

/// Taps what [finder] finds, scrolling to it first, and lets what opens appear.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  // Further down a list that is built as it scrolls.
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).hitTestable().first, const Offset(0, -250));
    await _frames(tester);
  }
  // To the middle of the screen: at the top it may lie under a pinned header.
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.5);
  await _frames(tester);
  await tester.tap(finder.first);
  await _frames(tester);
}

/// Closes the dialog or sheet on top, which has to be there.
Future<void> _close(WidgetTester tester) async {
  final open = find.byWidgetPredicate((w) => w is Dialog || w is BottomSheet);
  expect(open, findsWidgets);
  Navigator.of(tester.element(open.last)).pop();
  await _frames(tester);
}

void main() {
  for (final arabic in [false, true]) {
    final language = arabic ? 'Arabic' : 'English';
    final l = lookupAppLocalizations(Locale(arabic ? 'ar' : 'en'));

    testWidgets('dialogs and sheets fit at 360x740, text x2, in $language', (tester) async {
      final problems = <String>[];
      var where = 'start';
      final report = FlutterError.onError;
      FlutterError.onError = (details) {
        final place = RegExp(r'file:///\S+?/(lib|test)/\S+\.dart:\d+').firstMatch(details.toString())?.group(0);
        problems.add('$where: ${details.exceptionAsString().split('\n').first} ${place ?? ''}');
      };
      try {
        final router = await _app(tester, size: const Size(360, 740), textScale: 2, arabic: arabic);

        where = 'why these';
        await _tap(tester, find.text(l.recWhy));
        await _close(tester);

        where = 'report listing';
        await _open(tester, router, '/property/l1');
        await _tap(tester, find.byTooltip(l.reportTooltip));
        await _close(tester);

        where = 'block landlord';
        await _tap(tester, find.byIcon(Icons.more_vert_rounded));
        await _tap(tester, find.text(l.detailBlockLandlord));
        await _close(tester);

        where = 'write review';
        await _open(tester, router, '/property/l1/reviews');
        await _tap(tester, find.text(l.reviewWrite));
        await _close(tester);

        where = 'report review';
        await _tap(tester, find.text(l.reviewReport));
        await _close(tester);

        where = 'booking request';
        await _open(tester, router, '/property/l1/book');
        await _tap(tester, find.text(l.bookingKindBooking));

        where = 'reschedule';
        await _open(tester, router, StudentRoutes.myBookingsOf(BookingKind.visit));
        await _tap(tester, find.text(l.bookingReschedule));
        await _close(tester);

        where = 'cancel visit';
        await _tap(tester, find.text(l.commonCancel));
        await _close(tester);

        where = 'message options';
        await _open(tester, router, SharedRoutes.chat);
        await Scrollable.ensureVisible(tester.element(find.textContaining('deposit in cash')), alignment: 0.5);
        await _frames(tester);
        await tester.longPress(find.textContaining('deposit in cash'));
        await _frames(tester);
        await _close(tester);

        where = 'delete account';
        await _open(tester, router, SharedRoutes.profile);
        await _tap(tester, find.text(l.profileDeleteAccount));
        await _close(tester);
      } finally {
        FlutterError.onError = report;
      }
      expect(problems.toSet().join('\n'), isEmpty);
      await tester.pump(const Duration(seconds: 6));
    });
    for (final textScale in [1.0, 2.0]) {
      // A phone, one tall enough to lay out the whole of every list, and a wide window.
      for (final size in const [Size(360, 740), Size(360, 5000), Size(1280, 800)]) {
        testWidgets(
            'no screen overflows at ${size.width.round()}x${size.height.round()}, text x$textScale, in $language',
            (tester) async {
          final problems = <String>[];
          var where = 'start';
          final report = FlutterError.onError;
          FlutterError.onError = (details) {
            final text = details.toString();
            final place = RegExp(r'file:///\S+?/(lib|test)/\S+\.dart:\d+').firstMatch(text)?.group(0);
            problems.add('$where: ${details.exceptionAsString().split('\n').first} ${place ?? ''}');
          };
          try {
            final router = await _app(tester, size: size, textScale: textScale, arabic: arabic);
            for (final route in _routes) {
              where = route;
              await _open(tester, router, route);
            }
          } finally {
            FlutterError.onError = report;
          }
          expect(problems.toSet().join('\n'), isEmpty);
          await tester.pump(const Duration(seconds: 6));
        });
      }
    }

    // A phone, and a wide window with its rail.
    for (final (width, dark) in const [(360.0, false), (360.0, true), (1280.0, false), (1280.0, true)]) {
      testWidgets(
          'the screens meet the accessibility guidelines at ${width.round()}, ${dark ? 'dark' : 'light'}, in $language',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final router = await _app(tester, size: Size(width, 2000), arabic: arabic, dark: dark);
        final problems = <String>[];
        for (final route in _routes) {
          await _open(tester, router, route);
          for (final guideline in [androidTapTargetGuideline, labeledTapTargetGuideline, textContrastGuideline]) {
            final result = await guideline.evaluate(tester);
            if (!result.passed) problems.add('$route: ${result.reason}');
          }
        }
        expect(problems.join('\n'), isEmpty);
        semantics.dispose();
        await tester.pump(const Duration(seconds: 6));
      });
    }
  }
}
