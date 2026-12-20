// The landlord's requests page: the two cards and their counts over paged lists, the tabs under them,
// and the landlord screens at 360 px.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

final _en = lookupAppLocalizations(const Locale('en'));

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
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(const UserProfile(
        id: 'landlord-1',
        name: 'Abdelrahman Mohamed Hassan',
        email: 'omar@example.com',
        role: UserRole.landlord,
        phone: '0100000001',
      ));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A live query: delivers what was last [put] to every listener, now and later.
class _Query {
  List<Booking>? _items;
  Object? _failure;
  final _listeners = <(int, StreamController<List<Booking>>)>[];

  /// While true, a new listener gets nothing until the next [put].
  bool held = false;

  void put(List<Booking> items) {
    _items = items;
    held = false;
    for (final (limit, listener) in _listeners) {
      if (!listener.isClosed) listener.add(items.take(limit).toList());
    }
  }

  void fail(Object error) {
    _failure = error;
    for (final (_, listener) in _listeners) {
      if (!listener.isClosed) listener.addError(error);
    }
  }

  Stream<List<Booking>> watch(int limit) {
    late final StreamController<List<Booking>> controller;
    controller = StreamController<List<Booking>>(onListen: () {
      if (_failure != null) {
        controller.addError(_failure!);
      } else if (!held && _items != null) {
        controller.add(_items!.take(limit).toList());
      }
    });
    _listeners.add((limit, controller));
    return controller.stream;
  }
}

class _Bookings implements BookingRepository {
  final all = _Query();
  final pending = _Query();

  /// One request read on its own, as it changes.
  final one = StreamController<Booking?>.broadcast();
  final watched = <String>[];

  @override
  Stream<Booking?> watchById(String bookingId) {
    watched.add(bookingId);
    return one.stream;
  }

  /// Both queries answer for [bookings].
  void put(List<Booking> bookings) {
    all.put(bookings);
    pending.put([
      for (final b in bookings)
        if (b.status == BookingStatus.pending) b,
    ]);
  }

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => all.watch(limit);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(const []);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) => pending.watch(limit);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  _Chat([this.blocked = const []]);
  final List<BlockedUser> blocked;

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(blocked);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Properties implements PropertyRepository {
  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(const [
        Property(
          id: 'p1',
          title: 'Nile View Student Flat near the university main gate',
          address: '12 Tahrir St, Giza',
          area: '12 Tahrir St',
          university: '6th of October University',
          distanceKm: 1,
          monthlyRent: 1000000,
          deposit: 1,
          additionalCosts: '',
          type: PropertyType.privateRoom,
          gender: GenderPref.any,
          furnished: true,
          rooms: 2,
          availableBeds: 0,
          availability: AvailabilityStatus.fullyBooked,
          featured: false,
          rating: 0,
          reviewCount: 0,
          views: 123456,
          favoritesCount: 12345,
          description: '',
          rules: [],
          amenities: [],
          photos: [],
          landlordId: 'landlord-1',
          landlordName: 'Omar',
          landlordPhone: '',
          nearbyServices: [],
          createdAt: 0,
        ),
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Unused implements ReviewRepository, ReportRepository, AdminRepository, DeviceRepository, PushGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// A landlord [screen] with its cubits over [bookings].
Future<void> _pump(
  WidgetTester tester,
  _Bookings bookings, {
  Widget screen = const BookingRequestsScreen(),
  List<BlockedUser> blocked = const [],
  Size size = const Size(800, 40000),
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = SessionCubit(auth: _Auth(), users: _Users(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final chat = _Chat(blocked);
  final properties = _Properties();
  final unused = _Unused();
  final services = UniStayServices(
    auth: _Auth(),
    users: _Users(),
    properties: properties,
    reviews: unused,
    bookings: bookings,
    chat: chat,
    notifications: _Notifications(),
    reports: unused,
    admin: unused,
    devices: unused,
    push: unused,
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: services),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: bookings)),
        BlocProvider(create: (_) => LandlordPendingCubit(session: session, bookings: bookings)),
        BlocProvider(create: (_) => LandlordBookingsCubit(session: session, bookings: bookings)),
        BlocProvider<LandlordAgendaCubit>(create: (_) => LandlordAgendaCubit(session: session, bookings: bookings)),
        BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: properties)),
        BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
        BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
      ],
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: screen,
      ),
    ),
  );
  await _frames(tester);
}

String _day(int offset) => isoDate(DateTime.now().add(Duration(days: offset)));

Booking _request(
  String name, {
  BookingKind kind = BookingKind.booking,
  BookingStatus status = BookingStatus.pending,
  int offset = 10,
  int createdAt = 1000,
}) =>
    Booking(
      id: name,
      propertyId: 'p1',
      propertyTitle: 'Nile View Student Flat',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 'student-$name',
      studentName: name,
      studentPhone: '01000000000',
      landlordId: 'landlord-1',
      kind: kind,
      date: _day(offset),
      timeSlot: kind == BookingKind.visit ? '11:00 AM' : Booking.moveInSlot,
      durationMonths: kind == BookingKind.booking ? 12 : null,
      roomOption: '',
      notes: 'Is the room still free?',
      status: status,
      createdAt: createdAt,
      studentVerified: true,
    );

SelectCard _card(WidgetTester tester, BookingKind kind) => tester.widget<SelectCard>(find.byKey(ValueKey(kind)));

/// The waiting and total counts a card shows.
(String?, String?) _counts(WidgetTester tester, BookingKind kind) {
  final card = _card(tester, kind);
  return (card.highlight, card.caption);
}

(String, String) _shows(String waiting, String total) => (_en.requestsWaiting(waiting), _en.requestsTotal(total));

/// Where the characters really land: right to left text moves a bare plus to the other side.
void _expectPlusAfterNumber(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText)));
  final plain = paragraph.text.toPlainText();
  final plus = plain.indexOf('+');
  Rect box(int at) =>
      paragraph.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1)).single.toRect();
  expect(box(plus).left, greaterThanOrEqualTo(box(plus - 1).right - 0.5), reason: plain);
}

Future<void> _choose(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await _frames(tester);
}

void main() {
  testWidgets('each card counts its own kind, and only unanswered requests still ahead are waiting', (tester) async {
    final bookings = _Bookings()
      ..put([
        _request('Sara'),
        _request('Omar', offset: -3),
        _request('Mona', status: BookingStatus.accepted),
        _request('Hany', status: BookingStatus.rejected),
        _request('Dina', kind: BookingKind.visit),
        _request('Aly', kind: BookingKind.visit),
      ]);
    await _pump(tester, bookings);

    expect(_counts(tester, BookingKind.booking), _shows('1', '4'));
    expect(_counts(tester, BookingKind.visit), _shows('2', '2'));
    expect(_card(tester, BookingKind.booking).selected, isTrue);
    expect(_card(tester, BookingKind.visit).selected, isFalse);
    // Booking requests that need an answer come first.
    expect(find.textContaining('Sara'), findsOneWidget);
    for (final other in ['Omar', 'Mona', 'Hany', 'Dina', 'Aly']) {
      expect(find.textContaining(other), findsNothing, reason: other);
    }

    await _choose(tester, 'Upcoming');
    expect(find.textContaining('Mona'), findsOneWidget);
    expect(find.textContaining('Sara'), findsNothing);

    await _choose(tester, 'History');
    expect(find.textContaining('Omar'), findsOneWidget);
    expect(find.textContaining('Hany'), findsOneWidget);
    expect(find.textContaining('Mona'), findsNothing);

    // The tab stays when the other card is chosen.
    await _choose(tester, 'Visit requests');
    expect(_card(tester, BookingKind.visit).selected, isTrue);
    expect(find.text(_en.landlordNoRequestsInView), findsOneWidget);
    await _choose(tester, 'Needs answer');
    expect(find.textContaining('Dina'), findsOneWidget);
    expect(find.textContaining('Aly'), findsOneWidget);
    expect(find.text(_en.commonLoadMore), findsNothing);
  });

  testWidgets('a request a notification asks for is shown first, framed, even when no page holds it', (tester) async {
    final bookings = _Bookings()..put([_request('Sara'), _request('Mona', status: BookingStatus.accepted)]);
    final old = _request('Old', kind: BookingKind.visit, status: BookingStatus.accepted, offset: 3, createdAt: 1);
    await _pump(tester, bookings, screen: BookingRequestsScreen(target: RequestsTarget(old.kind, focus: old)));

    expect(bookings.watched, ['Old']);
    expect(_card(tester, BookingKind.visit).selected, isTrue);
    final framed = find.byType(RequestHighlight);
    expect(find.descendant(of: framed, matching: find.textContaining('Old')), findsOneWidget);

    // It is followed while it shows: cancelled, it leaves the upcoming ones.
    bookings.one.add(_request('Old', kind: BookingKind.visit, status: BookingStatus.cancelled, offset: 3));
    await _frames(tester);
    expect(find.textContaining('Old'), findsNothing);
    await _choose(tester, 'History');
    expect(find.descendant(of: framed, matching: find.textContaining('Old')), findsOneWidget);
  });

  testWidgets('before the lists arrive the cards show no number and the page no empty message', (tester) async {
    final bookings = _Bookings();
    await _pump(tester, bookings, size: const Size(800, 1600));

    expect(_counts(tester, BookingKind.booking), _shows('…', '…'));
    expect(_counts(tester, BookingKind.visit), _shows('…', '…'));
    expect(find.byType(EmptyState), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    bookings.put(const []);
    await _frames(tester);
    expect(_counts(tester, BookingKind.booking), _shows('0', '0'));
    expect(find.text(_en.landlordNoRequestsInView), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('while there are more pages no count claims to be exact, not even zero', (tester) async {
    // The newest page holds only answered booking requests; the older ones are still unread.
    final bookings = _Bookings()
      ..put([
        for (var i = 0; i < PageSizes.bookings; i++)
          _request('Done $i', status: BookingStatus.rejected, createdAt: 5000 - i),
        _request('Old visit', kind: BookingKind.visit, status: BookingStatus.accepted, createdAt: 1),
      ]);
    await _pump(tester, bookings);

    // Every waiting request has been read, so those zeros are real; no total is.
    expect(_counts(tester, BookingKind.booking), _shows('0', '50+'));
    expect(_counts(tester, BookingKind.visit), _shows('0', '0+'));
    expect(find.text(_en.landlordNoRequestsInView), findsOneWidget);

    await _choose(tester, 'Visit requests');
    await _choose(tester, 'Upcoming');
    expect(find.text(_en.requestsNoneLoadedYet), findsOneWidget);
    expect(find.text(_en.landlordNoRequestsInView), findsNothing);

    // Held back, to see the page while the next one is on its way.
    bookings.all.held = true;
    await tester.tap(find.text(_en.commonLoadMore));
    await tester.pump();
    await tester.pump();
    expect(_counts(tester, BookingKind.booking), _shows('0', '50+'));
    expect(find.text(_en.requestsNoneLoadedYet), findsNothing);
    expect(find.text(_en.landlordNoRequestsInView), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    bookings.all.put([
      for (var i = 0; i < PageSizes.bookings; i++)
        _request('Done $i', status: BookingStatus.rejected, createdAt: 5000 - i),
      _request('Old visit', kind: BookingKind.visit, status: BookingStatus.accepted, createdAt: 1),
    ]);
    await _frames(tester);
    expect(find.textContaining('Old visit'), findsOneWidget);
    expect(_counts(tester, BookingKind.booking), _shows('0', '50'));
    expect(_counts(tester, BookingKind.visit), _shows('0', '1'));
    expect(find.text(_en.commonLoadMore), findsNothing);
  });

  testWidgets('a waiting request older than the newest page is counted and listed', (tester) async {
    final answered = [
      for (var i = 0; i < PageSizes.bookings; i++)
        _request('Done $i', status: BookingStatus.rejected, createdAt: 5000 - i),
    ];
    final old = _request('Patient Nour', createdAt: 1);
    final bookings = _Bookings()..put([...answered, old]);
    await _pump(tester, bookings);

    expect(_counts(tester, BookingKind.booking), _shows('1', '51+'));
    expect(find.textContaining('Patient Nour'), findsOneWidget);
    // All waiting requests are here: nothing more to load on this tab.
    expect(find.text(_en.commonLoadMore), findsNothing);
  });

  testWidgets('with more waiting than a page the waiting count says there may be more', (tester) async {
    final bookings = _Bookings()
      ..put([for (var i = 0; i < PageSizes.bookings + 2; i++) _request('Student $i', createdAt: 5000 - i)]);
    await _pump(tester, bookings);

    expect(_counts(tester, BookingKind.booking), _shows('50+', '50+'));
    expect(_counts(tester, BookingKind.visit), _shows('0+', '0+'));

    await tester.tap(find.text(_en.commonLoadMore));
    await _frames(tester);
    expect(_counts(tester, BookingKind.booking), _shows('52', '52+'));
    expect(_counts(tester, BookingKind.visit), _shows('0', '0+'));
  });

  for (final language in ['en', 'ar']) {
    testWidgets('the plus of an "N+" count is drawn after the number ($language)', (tester) async {
      final l = lookupAppLocalizations(Locale(language));
      final bookings = _Bookings()
        ..put([for (var i = 0; i < PageSizes.bookings + 2; i++) _request('Student $i', createdAt: 5000 - i)]);
      await _pump(tester, bookings, locale: Locale(language));

      for (final count in [l.requestsWaiting, l.requestsTotal]) {
        _expectPlusAfterNumber(tester, find.text(count('50+')));
        _expectPlusAfterNumber(tester, find.text(count('0+')));
      }

      await _pump(tester, bookings, screen: const DashboardScreen(), locale: Locale(language));
      _expectPlusAfterNumber(tester, find.text('50+'));
    });
  }

  testWidgets('a list that cannot be read shows no number and says so', (tester) async {
    final bookings = _Bookings();
    bookings.all.fail(StateError('unavailable'));
    bookings.pending.fail(StateError('unavailable'));
    await _pump(tester, bookings, size: const Size(800, 1600));

    expect(_counts(tester, BookingKind.booking), _shows('–', '–'));
    expect(find.text(_en.requestsLoadFailed), findsOneWidget);
    expect(find.byType(EmptyState), findsNothing);
  });

  testWidgets("a blocked student's closed requests are not counted", (tester) async {
    final bookings = _Bookings()
      ..put([
        _request('Sara'),
        _request('Omar'),
        _request('Mona', status: BookingStatus.accepted),
      ]);
    await _pump(tester, bookings, blocked: const [
      BlockedUser(id: 'student-Omar', name: 'Omar', createdAt: 1),
      BlockedUser(id: 'student-Mona', name: 'Mona', createdAt: 1),
    ]);

    // The accepted one stays: the landlord can still cancel it.
    expect(_counts(tester, BookingKind.booking), _shows('1', '2'));
  });

  testWidgets('the new list fades in, and at once with animations off', (tester) async {
    double opacity() => tester.widget<SliverOpacity>(find.byType(SliverOpacity)).opacity;
    final bookings = _Bookings()..put([_request('Sara')]);
    await _pump(tester, bookings);

    await tester.tap(find.text('History'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacity(), inExclusiveRange(0, 1));
    await _frames(tester);
    expect(opacity(), 1);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.text('Upcoming'));
    await tester.pump();
    expect(opacity(), 1);
  });

  testWidgets('the dashboard shows no pending number before the requests arrive', (tester) async {
    final bookings = _Bookings();
    await _pump(tester, bookings, screen: const DashboardScreen());

    expect(find.text('…'), findsOneWidget);
    bookings.put([_request('Sara'), _request('Omar')]);
    await _frames(tester);
    expect(find.text('…'), findsNothing);
    expect(find.text('2'), findsOneWidget);
  });

  // The test font is much wider than the app's, so a layout that fits here has room to spare.
  const screens = <String, Widget>{
    'requests': BookingRequestsScreen(),
    'dashboard': DashboardScreen(),
    'properties': MyPropertiesScreen(),
  };
  for (final MapEntry(key: name, value: screen) in screens.entries) {
    for (final language in ['en', 'ar']) {
      for (final (brightness, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
        testWidgets('$name fits 360px in $language, $brightness', (tester) async {
          final bookings = _Bookings()
            ..put([
              _request('Abdelrahman Mohamed Hassan'),
              _request('Expired', offset: -300),
              _request('Accepted', status: BookingStatus.accepted, kind: BookingKind.visit),
              for (var i = 0; i < PageSizes.bookings; i++) _request('Student $i', createdAt: i),
            ]);
          await _pump(
            tester,
            bookings,
            screen: screen,
            size: const Size(360, 2400),
            locale: Locale(language),
            theme: theme,
          );
          expect(tester.takeException(), isNull);

          if (screen is BookingRequestsScreen) {
            final l = lookupAppLocalizations(Locale(language));
            await _choose(tester, l.bookingsHistory);
            expect(find.byType(BookingWhenLine), findsOneWidget);
            await _choose(tester, l.requestKindVisits);
            await _choose(tester, l.bookingsUpcoming);
            expect(find.byType(BookingWhenLine), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  }

  testWidgets('the dashboard cards grow with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bookings = _Bookings()..put(const []);
    // No listings, so only the header and the four cards carry text that grows.
    await _pump(tester, bookings, screen: const DashboardScreen(), size: const Size(500, 2400));

    expect(tester.takeException(), isNull);
  });

  group('the phone number of the student', () {
    testWidgets('is not shown while the request waits for an answer', (tester) async {
      await _pump(tester, _Bookings()..put([_request('Sara')]));

      expect(find.textContaining('01000000000', findRichText: true), findsNothing);
      expect(find.byKey(const Key('phone-call')), findsNothing);
      expect(find.byKey(const Key('phone-whatsapp')), findsNothing);
      expect(find.text('Chat'), findsOneWidget, reason: 'the chat is how to reach them before accepting');
    });

    testWidgets('is shown with Call and WhatsApp once the request is accepted', (tester) async {
      await _pump(tester, _Bookings()..put([_request('Mona', status: BookingStatus.accepted)]));
      await _choose(tester, 'Upcoming');

      expect(find.textContaining('01000000000', findRichText: true), findsOneWidget);
      expect(find.byKey(const Key('phone-call')), findsOneWidget);
      expect(find.byKey(const Key('phone-whatsapp')), findsOneWidget);
    });
  });
}
