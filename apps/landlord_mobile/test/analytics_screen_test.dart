// The landlord's analytics: the ways in from the dashboard, the figures of every listing and of one,
// the order of the list, the daily chart, what shows when a list cannot be read, and the pages at 360 px.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:landlord_mobile/screens/analytics_screens.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

final _en = lookupAppLocalizations(const Locale('en'));

const _landlord = UserProfile(
  id: 'landlord-1',
  name: 'Omar Hassan',
  email: 'omar@example.com',
  role: UserRole.landlord,
);

Property _listing(String id, String title,
        {int views = 0, int saves = 0, double rating = 0, int reviews = 0, String landlordId = 'landlord-1'}) =>
    Property(
      id: id,
      title: title,
      address: '12 Tahrir St, Giza',
      area: 'Dokki',
      university: '6th of October University',
      distanceKm: 1,
      monthlyRent: 3500,
      deposit: 1,
      additionalCosts: '',
      type: PropertyType.privateRoom,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: rating,
      reviewCount: reviews,
      views: views,
      favoritesCount: saves,
      description: '',
      rules: const [],
      amenities: const [],
      photos: const [],
      landlordId: landlordId,
      landlordName: 'Omar',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

final _nile = _listing('p1', 'Nile View Flat', views: 200, saves: 20, rating: 3, reviews: 1);
final _garden = _listing('p2', 'Garden Rooms', views: 80, saves: 30, rating: 5, reviews: 1);

var _next = 0;

Booking _request(String propertyId,
        {BookingKind kind = BookingKind.booking, BookingStatus status = BookingStatus.pending, int createdAt = 1}) =>
    Booking(
      id: 'b${_next++}',
      propertyId: propertyId,
      propertyTitle: 'A listing',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 'student',
      studentName: 'Sara',
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: kind,
      date: '2099-12-01',
      timeSlot: Booking.moveInSlot,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: createdAt,
    );

/// 120 requests for the first listing (far more than a page of the live lists) and 3 for the second.
List<Booking> _requests() => [
      for (var i = 0; i < 60; i++) _request('p1', status: BookingStatus.accepted),
      for (var i = 0; i < 30; i++) _request('p1', kind: BookingKind.visit, status: BookingStatus.cancelled),
      for (var i = 0; i < 30; i++) _request('p1', status: BookingStatus.rejected),
      _request('p2', status: BookingStatus.accepted),
      _request('p2', kind: BookingKind.visit),
      _request('p2', kind: BookingKind.visit),
    ];

Review _review(String propertyId, {required double security, required double water}) => Review(
      id: 'r${_next++}',
      propertyId: propertyId,
      userId: 'student',
      userName: 'Sara',
      rating: 4,
      categories: ReviewCategories(
        security: security,
        cleanliness: 4,
        electricity: 4,
        water: water,
        landlord: 4,
        value: 4,
      ),
      comment: 'Fine',
      createdAt: 0,
    );

/// The id of the day `back` days before today in Cairo.
String _day(int back) => dayId(lastDays(cairoDate(DateTime.now()), back + 1).first);

/// Daily figures of the two listings: today, and 6, 20 and 60 days ago.
Map<String, List<DailyStats>> _figures() => {
      'p1': [
        DailyStats(day: _day(60), views: 40, saves: 4),
        DailyStats(day: _day(20), views: 10, requests: 2, accepted: 1),
        DailyStats(day: _day(6), views: 8, saves: 2),
        DailyStats(day: _day(0), views: 2, saves: 1, requests: 1),
      ],
      'p2': [DailyStats(day: _day(0), views: 6, requests: 3, accepted: 2)],
    };

class _Auth implements AuthRepository {
  @override
  Stream<String?> authStateChanges() => Stream.value('landlord-1');

  @override
  String? get currentUserId => 'landlord-1';

  @override
  bool get isEmailVerified => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserRepository {
  /// The figure the server keeps; null while there is too little to say.
  ReplyTime? reply;
  bool replyFails = false;

  @override
  Future<ReplyTime?> replyTime(String landlordId) async {
    if (replyFails) throw StateError('unavailable');
    return reply;
  }

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties implements PropertyRepository {
  _Properties(this.listings, this.daily);
  List<Property> listings;
  final Map<String, List<DailyStats>> daily;
  bool dailyFails = false;

  /// What [dailyStats] was asked: the listing, the landlord and the first day.
  final dailyAsked = <(String, String, String)>[];
  bool fails = false;

  /// While set, [allByLandlord] answers only once it completes.
  Completer<void>? gate;
  final asked = <String>[];

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) =>
      Stream.value([for (final p in listings) if (p.landlordId == landlordId) p]);

  @override
  Future<List<Property>> allByLandlord(String landlordId) async {
    asked.add(landlordId);
    await gate?.future;
    if (fails) throw StateError('unavailable');
    return [for (final p in listings) if (p.landlordId == landlordId) p];
  }

  @override
  Future<List<DailyStats>> dailyStats(String propertyId,
      {required String landlordId, required String fromDay}) async {
    dailyAsked.add((propertyId, landlordId, fromDay));
    if (dailyFails) throw StateError('unavailable');
    return [
      for (final d in daily[propertyId] ?? const <DailyStats>[])
        if (d.day.compareTo(fromDay) >= 0) d
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings implements BookingRepository {
  _Bookings(this.requests);
  final List<Booking> requests;
  bool fails = false;

  /// The listings [allForLandlord] was asked about (null: all of them).
  final asked = <String?>[];

  @override
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId}) async {
    asked.add(propertyId);
    if (fails) throw StateError('unavailable');
    return [for (final b in requests) if (propertyId == null || b.propertyId == propertyId) b];
  }

  // The live lists hold a page: analytics must not be counted from them.
  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) =>
      Stream.value(requests.take(limit).toList());

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reviews implements ReviewRepository {
  _Reviews(this.reviews);
  final List<Review> reviews;
  bool fails = false;
  final asked = <List<String>>[];

  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async {
    asked.add(propertyIds);
    if (fails) throw StateError('unavailable');
    return [for (final r in reviews) if (propertyIds.contains(r.propertyId)) r];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Push implements PushGateway {
  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => const Stream.empty();

  @override
  Stream<PushTarget> get opened => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reports implements ReportRepository {
  final reviews = <ReviewReport>[];

  @override
  Future<void> submitReview(ReviewReport report) async => reviews.add(report);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Unused implements AdminRepository, DeviceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _App {
  _App({List<Property>? listings, List<Booking>? requests, List<Review>? reviews, Map<String, List<DailyStats>>? daily})
      : properties = _Properties(listings ?? [_nile, _garden], daily ?? _figures()),
        bookings = _Bookings(requests ?? _requests()),
        reviews = _Reviews(reviews ?? [_review('p1', security: 2, water: 5), _review('p2', security: 5, water: 1)]);

  final _Properties properties;
  final _Bookings bookings;
  final _Reviews reviews;
  final reports = _Reports();
  final users = _Users();
  late final GoRouter router;
}

/// The landlord app's router, on the dashboard.
Future<_App> _pump(
  WidgetTester tester, {
  _App? app,
  Size size = const Size(800, 6000),
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 0.6,
}) async {
  final a = app ?? _App();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the app's, so the text is scaled down to fit the shell's tabs.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final users = a.users;
  final chat = _Chat();
  final notifications = _Notifications();
  final unused = _Unused();
  final services = UniStayServices(
    auth: _Auth(),
    users: users,
    properties: a.properties,
    reviews: a.reviews,
    bookings: a.bookings,
    chat: chat,
    notifications: notifications,
    reports: a.reports,
    admin: unused,
    devices: unused,
    push: _Push(),
  );
  final session = SessionCubit(auth: services.auth, users: users, requiredRole: UserRole.landlord);
  addTearDown(session.close);
  a.router = buildLandlordRouter(session);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: a.bookings)),
          BlocProvider(create: (_) => LandlordPendingCubit(session: session, bookings: a.bookings)),
          BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: a.bookings)),
          BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: a.bookings)),
          BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: a.properties)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => ConversationsCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => UnreadMessagesCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: notifications)),
        ],
        child: MaterialApp.router(
          routerConfig: a.router,
          theme: theme ?? AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
        ),
      ),
    ),
  );
  await _frames(tester);
  return a;
}

Future<void> _open(WidgetTester tester, _App app, String location) async {
  app.router.push(location);
  await _frames(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _frames(tester);
}

String _text(WidgetTester tester, Key key) => tester.widget<Text>(
    find.descendant(of: find.byKey(key), matching: find.byType(Text), matchRoot: true).first).data!;

String _total(WidgetTester tester, String name) => _text(tester, ValueKey('total-$name'));

String _cell(WidgetTester tester, BookingKind? kind, RequestState? state) =>
    _text(tester, ValueKey((kind, state)));

/// The value and bar length of one funnel stage.
(String, double) _stage(WidgetTester tester, int i) {
  final bar = find.byKey(ValueKey('funnel-$i'));
  final value = tester.widget<Text>(find.descendant(of: bar, matching: find.byType(Text)).last).data!;
  return (value, tester.widget<LinearProgressIndicator>(
      find.descendant(of: bar, matching: find.byType(LinearProgressIndicator))).value!);
}

/// The listings on the all-properties page, top to bottom.
List<String> _order(WidgetTester tester) {
  final ids = ['p1', 'p2'];
  ids.sort((a, b) =>
      tester.getTopLeft(find.byKey(ValueKey(a))).dy.compareTo(tester.getTopLeft(find.byKey(ValueKey(b))).dy));
  return ids;
}

Future<void> _sortBy(WidgetTester tester, String label) async {
  await _tap(tester, find.byKey(const ValueKey('analytics-sort')));
  final item = find.text(label).last;
  await tester.scrollUntilVisible(item, 60, scrollable: find.byType(Scrollable).last);
  await _tap(tester, item);
}

Finder _rows(String tooltip) => find.byTooltip(tooltip);

/// Whether the chevron [icon] points left on screen: its glyph, mirrored or not.
bool _pointsLeft(WidgetTester tester, Finder icon) {
  final mirrored = find.descendant(of: icon, matching: find.byType(Transform)).evaluate().isNotEmpty;
  return (tester.widget<Icon>(icon).icon == Icons.chevron_left_rounded) != mirrored;
}

/// The total and the busiest day the chart's card shows.
(String, String) _daily(WidgetTester tester) =>
    (_text(tester, const ValueKey('daily-total')), _text(tester, const ValueKey('daily-peak')));

Finder get _bars => find.byWidgetPredicate((w) {
      final key = w.key;
      return w is Tooltip && key is ValueKey<String> && key.value.startsWith('day-');
    });

/// How tall the bar of the day `back` days ago is, from 0 to 1.
double _height(WidgetTester tester, int back) => tester
    .widget<FractionallySizedBox>(find.descendant(
        of: find.byKey(ValueKey('day-${_day(back)}')), matching: find.byType(FractionallySizedBox)))
    .heightFactor!;

void main() {
  for (final code in ['en', 'ar']) {
    testWidgets('My Properties says which listing was inspected, and when, at 360 px ($code)', (tester) async {
      final inspected = _nile.copyWith(
          inspection: () => const Inspection(date: '2026-11-20', note: 'Visited.', at: 1));
      final app = await _pump(tester,
          app: _App(listings: [inspected, _garden]), size: const Size(360, 3000), locale: Locale(code));
      await _open(tester, app, LandlordRoutes.properties);

      expect(tester.takeException(), isNull);
      final badge = tester.widget<InspectedBadge>(find.byType(InspectedBadge));
      final l = lookupAppLocalizations(Locale(code));
      expect(badge.label, inspectedText(l, inspected.inspection!));
      expect(find.ancestor(of: find.byType(InspectedBadge), matching: find.widgetWithText(SurfaceCard, 'Nile View Flat')),
          findsOneWidget);
    });
  }

  testWidgets('the daily chart adds up the listings, for 30 days of views to begin with', (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsDailyTitle), findsOneWidget);
    expect(find.text(_en.analyticsDailyNote), findsOneWidget);
    expect(_bars, findsNWidgets(30));
    expect(_daily(tester), ('26', '10'));
    expect(_height(tester, 20), 1.0);
    expect(_height(tester, 0), 0.8);
    expect(_height(tester, 6), 0.8);
    expect(_height(tester, 1), 0);
    // Each listing was asked about once, for the longest range, as this landlord.
    expect(app.properties.dailyAsked,
        [('p1', 'landlord-1', _day(89)), ('p2', 'landlord-1', _day(89))]);
  });

  testWidgets('the range and the figure are chosen without reading again', (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analytics);

    await _tap(tester, find.byKey(const ValueKey('range-7')));
    expect(_bars, findsNWidgets(7));
    expect(_daily(tester), ('16', '8'));

    await _tap(tester, find.byKey(const ValueKey('range-90')));
    expect(_bars, findsNWidgets(90));
    expect(_daily(tester), ('66', '40'));
    expect(_height(tester, 60), 1.0);

    await _tap(tester, find.byKey(const ValueKey('daily-saves')));
    expect(_daily(tester), ('7', '4'));
    await _tap(tester, find.byKey(const ValueKey('daily-requests')));
    expect(_daily(tester), ('6', '4'));
    await _tap(tester, find.byKey(const ValueKey('daily-accepted')));
    expect(_daily(tester), ('3', '2'));
    expect(app.properties.dailyAsked, hasLength(2));
  });

  testWidgets('a bar says its date and value when tapped', (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analytics);
    final today = cairoDate(DateTime.now());
    final date = dateText(_en, DateTime(today.year, today.month, today.day).millisecondsSinceEpoch);

    // The last date stands under the bars.
    expect(find.text(date), findsOneWidget);
    await _tap(tester, find.byKey(ValueKey('day-${_day(0)}')));

    expect(find.text(_en.analyticsDayValue(date, '8')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await _frames(tester);
  });

  testWidgets("one listing's page shows its own days only", (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analyticsOf('p2'));

    expect(_daily(tester), ('6', '6'));
    expect(app.properties.dailyAsked, [('p2', 'landlord-1', _day(89))]);
  });

  testWidgets('a range with nothing recorded says so instead of drawing bars', (tester) async {
    final app = await _pump(tester, app: _App(daily: {
      'p1': [DailyStats(day: _day(40), views: 3)]
    }));
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsDailyEmpty), findsOneWidget);
    expect(_bars, findsNothing);
    expect(_daily(tester), ('0', '0'));
    expect(find.text(_en.analyticsDailyNote), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('range-90')));
    expect(find.text(_en.analyticsDailyEmpty), findsNothing);
    expect(_daily(tester), ('3', '3'));
  });

  testWidgets('daily figures that cannot be read show no chart, until a retry reads them', (tester) async {
    final app = await _pump(tester);
    app.properties.dailyFails = true;
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsDailyFailed), findsOneWidget);
    expect(_bars, findsNothing);
    expect(find.byKey(const ValueKey('daily-total')), findsNothing);
    // The rest of the page is as ever.
    expect(_total(tester, 'requests'), '123');

    app.properties.dailyFails = false;
    await _tap(tester, find.text(_en.commonRetry));
    expect(find.text(_en.analyticsDailyFailed), findsNothing);
    expect(_daily(tester), ('26', '10'));
  });

  for (final language in ['en', 'ar']) {
    testWidgets('time runs from the start of the chart ($language)', (tester) async {
      final app = await _pump(tester, locale: Locale(language));
      await _open(tester, app, LandlordRoutes.analytics);

      double x(int back) => tester.getCenter(find.byKey(ValueKey('day-${_day(back)}'))).dx;
      expect(x(29) > x(0), language == 'ar');
    });
  }

  testWidgets("a dashboard row opens that listing's analytics, and back returns", (tester) async {
    final app = await _pump(tester);
    expect(_rows(_en.analyticsOpen), findsNWidgets(2));

    // The title is on a card of the listings row and on a row of the performance card: the row opens analytics.
    await _tap(
        tester,
        find.descendant(
            of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PerformanceRow'),
            matching: find.text('Garden Rooms')));

    expect(find.byType(AnalyticsScreen), findsOneWidget);
    expect(tester.widget<AnalyticsScreen>(find.byType(AnalyticsScreen)).propertyId, 'p2');
    expect(_total(tester, 'views'), '80');
    expect(_total(tester, 'saves'), '30');
    expect(_total(tester, 'requests'), '3');
    // One listing: nothing to sort, and only its own requests and reviews are read.
    expect(find.byKey(const ValueKey('analytics-sort')), findsNothing);
    expect(app.bookings.asked, ['p2']);
    expect(app.reviews.asked, [
      ['p2']
    ]);

    await _tap(tester, find.byIcon(Icons.chevron_left_rounded));
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(AnalyticsScreen), findsNothing);
  });

  testWidgets('"View all analytics" counts every request, beyond the pages of the request lists', (tester) async {
    await _pump(tester);

    await _tap(tester, find.text(_en.analyticsViewAll));

    expect(find.text(_en.analyticsAllProperties), findsOneWidget);
    expect(find.text(_en.analyticsLifetimeNote), findsOneWidget);
    expect(_total(tester, 'views'), '280');
    expect(_total(tester, 'saves'), '50');
    expect(_total(tester, 'requests'), '123');
    expect(_cell(tester, BookingKind.booking, RequestState.accepted), '61');
    expect(_cell(tester, BookingKind.booking, RequestState.rejected), '30');
    expect(_cell(tester, BookingKind.visit, RequestState.cancelled), '30');
    expect(_cell(tester, BookingKind.visit, RequestState.pending), '2');
    expect(_cell(tester, null, RequestState.accepted), '61');
    expect(_cell(tester, BookingKind.booking, null), '91');
    expect(_cell(tester, BookingKind.visit, null), '32');
    expect(_cell(tester, null, null), '123');
    expect(_text(tester, const ValueKey('acceptance')), '50%');
    expect(_text(tester, const ValueKey('cancellation')), '24%');
    expect(_text(tester, const ValueKey('rating')), '4.0');
    expect(find.text(_en.reviewCountText(2)), findsOneWidget);
    final security = find.byKey(const ValueKey('category-Security'));
    expect(find.descendant(of: security, matching: find.text('3.5')), findsOneWidget);

    expect([for (var i = 0; i < 4; i++) _stage(tester, i)],
        [('280', 1.0), ('50', 50 / 280), ('123', 123 / 280), ('61', 61 / 280)]);
  });

  testWidgets('the list sorts by a chosen figure, and a row opens the listing', (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analytics);

    // Most viewed first to begin with.
    expect(_order(tester), ['p1', 'p2']);
    expect(_text(tester, const ValueKey('sorted-p1')), '200');

    await _sortBy(tester, _en.analyticsSaves);
    expect(_order(tester), ['p2', 'p1']);
    expect(_text(tester, const ValueKey('sorted-p2')), '30');

    await _sortBy(tester, _en.analyticsAcceptanceRate);
    expect(_order(tester), ['p1', 'p2']);
    expect(_text(tester, const ValueKey('sorted-p1')), '50%');
    expect(_text(tester, const ValueKey('sorted-p2')), '33%');

    await _sortBy(tester, _en.analyticsCategoryScore(_en.reviewCategorySecurity));
    expect(_order(tester), ['p2', 'p1']);
    expect(_text(tester, const ValueKey('sorted-p2')), '5.0');

    await _tap(tester, find.text('Nile View Flat'));
    expect(tester.widget<AnalyticsScreen>(find.byType(AnalyticsScreen)).propertyId, 'p1');
    expect(_total(tester, 'requests'), '120');

    // Back on the list, in the order it was left.
    await _tap(tester, find.byIcon(Icons.chevron_left_rounded));
    expect(_order(tester), ['p2', 'p1']);
  });

  testWidgets('a listing nobody has asked for or reviewed shows no rate or score', (tester) async {
    final app = await _pump(tester, app: _App(listings: [_listing('p1', 'New Flat')], requests: [], reviews: []));
    await _open(tester, app, LandlordRoutes.analyticsOf('p1'));

    expect(_total(tester, 'requests'), '0');
    expect(_text(tester, const ValueKey('acceptance')), '–');
    expect(_text(tester, const ValueKey('cancellation')), '–');
    expect(find.byKey(const ValueKey('rating')), findsNothing);
    expect(find.text(_en.analyticsNoReviews), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      expect(_stage(tester, i), ('0', 0.0));
    }
  });

  testWidgets('requests that cannot be read show no number, until a retry reads them', (tester) async {
    final app = await _pump(tester);
    app.bookings.fails = true;
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsRequestsFailed), findsOneWidget);
    expect(_total(tester, 'requests'), '–');
    expect(find.byKey(const ValueKey((BookingKind.booking, RequestState.accepted))), findsNothing);
    expect(find.byKey(const ValueKey('acceptance')), findsNothing);
    expect(_stage(tester, 2), ('–', 0.0));
    expect(_stage(tester, 3), ('–', 0.0));
    // What the listings carry themselves is still shown.
    expect(_total(tester, 'views'), '280');
    expect(find.textContaining('Requests: – • Accepted: –'), findsNWidgets(2));

    app.bookings.fails = false;
    await _tap(tester, find.text(_en.commonRetry));
    expect(find.text(_en.analyticsRequestsFailed), findsNothing);
    expect(_total(tester, 'requests'), '123');
  });

  testWidgets('reviews that cannot be read show no category score', (tester) async {
    final app = await _pump(tester);
    app.reviews.fails = true;
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsReviewsFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('category-Security')), findsNothing);
    expect(find.text(_en.analyticsNoReviews), findsNothing);
    expect(_text(tester, const ValueKey('rating')), '4.0');
    expect(_total(tester, 'requests'), '123');
  });

  testWidgets("a listing's page shows its reviews, newest first, and its owner reports one", (tester) async {
    Review written(String id, String comment, int createdAt) => Review(
          id: id,
          propertyId: 'p1',
          userId: 'student',
          userName: 'Sara',
          rating: 2,
          categories: const ReviewCategories.uniform(2),
          comment: comment,
          createdAt: createdAt,
        );
    final app = await _pump(tester,
        app: _App(reviews: [
          written('old', 'An older view.', 1),
          written('new', 'A rude view.', 2),
          _review('p2', security: 5, water: 1),
        ]));
    await _open(tester, app, LandlordRoutes.analyticsOf('p1'));

    expect(find.byType(ReviewCard), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('A rude view.')).dy,
        lessThan(tester.getTopLeft(find.text('An older view.')).dy));

    await _tap(tester,
        find.descendant(of: find.byKey(const ValueKey('review-new')), matching: find.text(_en.reviewReport)));
    await _tap(tester, find.text(_en.reviewReasonAbusive));

    final filed = app.reports.reviews.single;
    expect((filed.reviewId, filed.reporterId, filed.authorId, filed.text),
        ('new', 'landlord-1', 'student', 'A rude view.'));
    expect(find.text(_en.reviewReportSubmitted), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the page of every listing together lists no reviews', (tester) async {
    final app = await _pump(tester);
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.byType(ReviewCard), findsNothing);
  });

  testWidgets('listings that cannot be read show no figure; retry and refresh read again', (tester) async {
    final app = await _pump(tester);
    app.properties.fails = true;
    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.analyticsLoadFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('total-views')), findsNothing);

    app.properties.fails = false;
    await _tap(tester, find.text(_en.commonRetry));
    expect(_total(tester, 'views'), '280');

    app.properties.listings = [_nile];
    app.properties.gate = Completer<void>();
    await tester.tap(find.byTooltip(_en.commonRefresh));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('total-views')), findsNothing);
    app.properties.gate!.complete();
    await _frames(tester);
    expect(_total(tester, 'views'), '200');
    expect(app.properties.asked, everyElement('landlord-1'));
  });

  testWidgets('a landlord without listings gets no link from the dashboard, and the page says so', (tester) async {
    final app = await _pump(tester, app: _App(listings: []));
    expect(find.text(_en.analyticsViewAll), findsNothing);

    await _open(tester, app, LandlordRoutes.analytics);

    expect(find.text(_en.landlordNoPropertiesTitle), findsOneWidget);
    expect(app.bookings.asked, isEmpty);
  });

  testWidgets("another landlord's listing, or a removed one, shows no figures", (tester) async {
    final theirs = _listing('p9', 'Their Flat', views: 5, landlordId: 'someone-else');
    final app = await _pump(tester, app: _App(listings: [_nile, theirs]));

    for (final id in ['p9', 'gone']) {
      await _open(tester, app, LandlordRoutes.analyticsOf(id));
      expect(find.text(_en.landlordListingGone), findsOneWidget, reason: id);
      expect(find.byKey(const ValueKey('total-views')), findsNothing, reason: id);
      app.router.pop();
      await _frames(tester);
    }
    expect(app.bookings.asked, isEmpty);
    expect(app.reviews.asked, isEmpty);
  });

  testWidgets('a page opened directly leads back to the dashboard', (tester) async {
    final app = await _pump(tester);
    app.router.go(LandlordRoutes.analyticsOf('p1'));
    await _frames(tester);

    await _tap(tester, find.byIcon(Icons.chevron_left_rounded));

    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(AnalyticsScreen), findsNothing);
  });

  for (final language in ['en', 'ar']) {
    final rtl = language == 'ar';
    testWidgets('the arrows of the rows point to the end ($language)', (tester) async {
      final l = lookupAppLocalizations(Locale(language));
      final app = await _pump(tester, locale: Locale(language));
      Finder arrows(Finder within) =>
          find.descendant(of: within, matching: find.byIcon(Icons.chevron_right_rounded));

      final onDashboard = arrows(_rows(l.analyticsOpen));
      expect(onDashboard, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        expect(_pointsLeft(tester, onDashboard.at(i)), rtl);
        // At the row's end.
        final arrow = tester.getCenter(onDashboard.at(i)).dx;
        final row = tester.getCenter(_rows(l.analyticsOpen).at(i)).dx;
        expect(arrow < row, rtl);
      }

      await _open(tester, app, LandlordRoutes.analytics);
      final onList = arrows(find.byKey(const ValueKey('p1')));
      expect(_pointsLeft(tester, onList), rtl);
    });

    for (final (brightness, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
      testWidgets('the dashboard and both pages fit 360px in $language, $brightness', (tester) async {
        final long = _listing('p1', 'Nile View Student Flat near the university main gate',
            views: 1234567, saves: 123456, rating: 4.5, reviews: 12345);
        final app = await _pump(
          tester,
          app: _App(listings: [long, _garden]),
          size: const Size(360, 5000),
          locale: Locale(language),
          theme: theme,
          textScale: 1,
        );
        // The shell's tabs do not fit the test font at this size; they are not what is tried here.
        tester.takeException();

        for (final location in [LandlordRoutes.analytics, LandlordRoutes.analyticsOf('p1')]) {
          await _open(tester, app, location);
          expect(find.byKey(const ValueKey('funnel-0')), findsOneWidget);
          expect(tester.takeException(), isNull, reason: location);
          // The longest range, which has the most bars.
          await _tap(tester, find.byKey(const ValueKey('range-90')));
          expect(_bars, findsNWidgets(90));
          expect(tester.takeException(), isNull, reason: location);
          app.router.pop();
          await _frames(tester);
        }
      });
    }
  }

  testWidgets('the dashboard rows fit 360px with large numbers', (tester) async {
    for (final language in ['en', 'ar']) {
      await _pump(
        tester,
        app: _App(listings: [
          _listing('p1', 'Nile View Student Flat near the university main gate', views: 123456789, saves: 12345678)
        ]),
        size: const Size(360, 3000),
        locale: Locale(language),
        textScale: 0.8,
      );
      expect(tester.takeException(), isNull, reason: language);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  group('after sign-in', () {
    for (final path in [LandlordRoutes.analytics, LandlordRoutes.analyticsOf('p1')]) {
      testWidgets('a link to $path is returned to', (tester) async {
        final app = await _pump(tester);
        app.router.go(Uri(path: SharedRoutes.loading, queryParameters: {SharedRoutes.returnParam: path}).toString());
        await _frames(tester);

        expect(find.byType(AnalyticsScreen), findsOneWidget);
      });
    }
  });

  group('typical reply time', () {
    testWidgets('is shown with all the listings, with how many answers are behind it', (tester) async {
      final app = await _pump(tester);
      app.users.reply = const ReplyTime(minutes: 150, count: 12);
      await _open(tester, app, LandlordRoutes.analytics);

      expect(_text(tester, const ValueKey('reply-time')), _en.replyWithinHours(3));
      expect(find.text(_en.analyticsReplyNote(12)), findsOneWidget);
    });

    testWidgets('says when there is too little to tell, or that it could not be read', (tester) async {
      final app = await _pump(tester);
      await _open(tester, app, LandlordRoutes.analytics);
      expect(find.text(_en.analyticsReplyTooFew(ReplyTime.minimumSamples)), findsOneWidget);

      app.users.replyFails = true;
      await _tap(tester, find.byTooltip(_en.commonRefresh));
      expect(find.text(_en.analyticsReplyFailed), findsOneWidget);
    });

    testWidgets('is not on the page of one listing', (tester) async {
      final app = await _pump(tester);
      app.users.reply = const ReplyTime(minutes: 20, count: 8);
      await _open(tester, app, LandlordRoutes.analyticsOf('p1'));

      expect(find.text(_en.analyticsReplyTitle), findsNothing);
    });
  });
}
