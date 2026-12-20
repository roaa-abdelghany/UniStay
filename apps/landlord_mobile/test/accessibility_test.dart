// Every main screen of the landlord app on a 360 px wide phone, in English and Arabic, at the usual
// and at twice the text size: nothing overflows. At the usual size, in light and dark, Flutter's
// accessibility guidelines hold: touch targets of 48 px, a name on everything that can be tapped,
// and readable contrast.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

const _landlord = UserProfile(
  id: 'landlord-1',
  name: 'Mohamed Abdelrahman',
  email: 'landlord@example.com',
  role: UserRole.landlord,
  phone: '0100000000',
  favorites: [],
);

const _longTitle = 'A rather long listing title near the university campus';

Property _listing(String id, {bool hidden = false}) => Property.fromMap(id, {
      'title': id == 'p1' ? _longTitle : 'Flat $id',
      'address': '12 Tahrir St, Giza',
      'area': 'Giza',
      'university': '6th of October University',
      'distanceKm': 1.2,
      'monthlyRent': 12500,
      'deposit': 12500,
      'type': PropertyType.privateRoom.label,
      'rooms': 3,
      'availableBeds': 2,
      'availability': AvailabilityStatus.fewLeft.label,
      'views': 12840,
      'favoritesCount': 231,
      'rating': 4.5,
      'reviewCount': 2,
      'amenities': ['Wi-Fi'],
      'lat': 29.977,
      'lng': 30.948,
      'landlordId': 'landlord-1',
      'landlordName': 'Mohamed Abdelrahman',
      'createdAt': 1700000000000,
      'hidden': hidden,
    });

Booking _request(String id, BookingKind kind) => Booking(
      id: id,
      propertyId: 'p1',
      propertyTitle: _longTitle,
      propertyPhoto: '',
      propertyRent: 12500,
      studentId: 's1',
      studentName: 'Sara Adel Mahmoud',
      studentPhone: '0100000001',
      studentVerified: true,
      landlordId: 'landlord-1',
      kind: kind,
      date: '2099-12-01',
      timeSlot: '10:00 AM',
      durationMonths: kind == BookingKind.booking ? 9 : null,
      roomOption: 'Private Room',
      notes: 'I would like to see the room first.',
      status: BookingStatus.pending,
      createdAt: 1700000000000,
    );

class _Auth implements AuthRepository {
  final _uids = StreamController<String?>.broadcast();

  void restore() => _uids.add(_landlord.id);

  @override
  Stream<String?> authStateChanges() => _uids.stream;

  @override
  String? get currentUserId => _landlord.id;

  @override
  bool get isEmailVerified => true;

  @override
  String? get currentEmail => _landlord.email;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);

  @override
  Stream<Suspension?> watchSuspension(String uid) =>
      Stream.value(const Suspension(userId: 'landlord-1', reason: 'Test', adminId: 'a', createdAt: 1));

  @override
  Future<StudentCard?> studentCard(String studentId) async => const StudentCard(
      id: 's1',
      name: 'Sara Adel Mahmoud',
      university: '6th of October University',
      memberSince: 1700000000000,
      verified: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties implements PropertyRepository {
  final listings = [_listing('p1'), _listing('p2', hidden: true)];

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(listings);

  @override
  Future<List<Property>> allByLandlord(String landlordId) async => listings;

  @override
  Stream<Property?> watchById(String id) => Stream.value(listings.where((p) => p.id == id).firstOrNull);

  @override
  Future<String> contactPhone(String propertyId) async => '0100000000';

  @override
  Future<List<DailyStats>> dailyStats(String propertyId,
          {required String landlordId, required String fromDay}) async =>
      [DailyStats(day: dayId(cairoDate(DateTime.now())), views: 40, saves: 6, requests: 3, accepted: 2)];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings implements BookingRepository {
  final requests = [_request('b1', BookingKind.booking), _request('b2', BookingKind.visit)];

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(requests);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value(requests);

  @override
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId}) async => requests;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reviews implements ReviewRepository {
  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async => const [
        Review(
          id: 'p1__s1',
          propertyId: 'p1',
          userId: 's1',
          userName: 'Sara Adel Mahmoud',
          userAvatarUrl: null,
          rating: 4,
          categories: ReviewCategories.uniform(4),
          comment: 'Quiet and clean.',
          createdAt: 1700000000000,
          verifiedStudent: true,
        ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const [
        Conversation(
          id: 'p1__landlord-1__s1',
          participants: ['s1', 'landlord-1'],
          names: {'s1': 'Sara Adel Mahmoud', 'landlord-1': 'Mohamed Abdelrahman'},
          propertyId: 'p1',
          propertyTitle: _longTitle,
          lastText: 'Is the room still available next month?',
          lastSenderId: 's1',
          updatedAt: 1700000000000,
          unread: {'landlord-1': 12},
        ),
      ]);

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) => Stream.value(const []);

  @override
  Future<void> markThreadRead(String threadId, String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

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

class _Push implements PushGateway {
  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => const Stream.empty();

  @override
  Stream<PushTarget> get opened => const Stream.empty();

  @override
  Future<bool> isPermissionBlocked() async => false;

  @override
  Future<PushOutcome> enable(String uid) async => PushOutcome.registered;

  @override
  Future<void> disable(String uid) async {}

  @override
  Future<void> invalidate() async {}
}

class _Unused implements ReportRepository, AdminRepository, DeviceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _routes = [
  LandlordRoutes.dashboard,
  LandlordRoutes.properties,
  LandlordRoutes.requests,
  SharedRoutes.messages,
  SharedRoutes.profile,
  LandlordRoutes.newProperty,
  LandlordRoutes.editProperty('p2'),
  LandlordRoutes.analytics,
  LandlordRoutes.analyticsOf('p1'),
  LandlordRoutes.student('s1'),
  SharedRoutes.notifications,
  SharedRoutes.blockedPeople,
  SharedRoutes.verification,
  SharedRoutes.help,
  SharedRoutes.legal,
  SharedRoutes.editProfile,
  SharedRoutes.chat,
];

/// The landlord app, signed in, on its dashboard.
Future<GoRouter> _app(WidgetTester tester,
    {required Size size, double textScale = 1, bool arabic = false, bool dark = false}) async {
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
  final unused = _Unused();
  final auth = _Auth();
  final services = UniStayServices(
    auth: auth,
    users: _Users(),
    properties: _Properties(),
    reviews: _Reviews(),
    bookings: _Bookings(),
    chat: _Chat(),
    notifications: _Notifications(),
    reports: unused,
    admin: unused,
    devices: unused,
    push: _Push(),
    verifications: _Verifications(),
  );
  late GoRouter router;
  await tester.pumpWidget(UniStayAppRoot(
    key: UniqueKey(),
    services: services,
    role: UserRole.landlord,
    title: 'UniStay Landlord',
    routerBuilder: (session) => router = buildLandlordRouter(session),
    extraProviders: (session, s) => [
      BlocProvider<LandlordPropertiesCubit>(
          create: (_) => LandlordPropertiesCubit(session: session, properties: s.properties)),
      BlocProvider<LandlordBookingsCubit>(
          create: (_) => LandlordBookingsCubit(session: session, bookings: s.bookings)),
      BlocProvider<LandlordPendingCubit>(create: (_) => LandlordPendingCubit(session: session, bookings: s.bookings)),
      BlocProvider<LandlordBookingsCubit>(create: (_) => LandlordBookingsCubit(session: session, bookings: s.bookings)),
      BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: s.bookings)),
    ],
  ));
  auth.restore();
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
          threadId: 'p1__landlord-1__s1',
          propertyId: 'p1',
          propertyTitle: _longTitle,
          peerId: 's1',
          peerName: 'Sara Adel Mahmoud',
        )));
  } else {
    router.go(route);
  }
  await _frames(tester);
}

void main() {
  for (final arabic in [false, true]) {
    final language = arabic ? 'Arabic' : 'English';
    for (final textScale in [1.0, 2.0]) {
      // A phone, one tall enough to lay out the whole of every list, and a wide window.
      for (final size in const [Size(360, 740), Size(360, 6000), Size(1280, 800)]) {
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
        final router = await _app(tester, size: Size(width, 3000), arabic: arabic, dark: dark);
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
