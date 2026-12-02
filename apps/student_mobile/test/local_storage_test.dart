// What the device remembers for a student: search filters, the comparison and unsent drafts. Only
// that account sees them, and signing out or deleting the account removes them.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:student_mobile/screens/booking_screens.dart';
import 'package:student_mobile/screens/reviews_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

const _noteKey = 'v1/student-1/draft/booking/listing-1';
const _reviewKey = 'v1/student-1/draft/review/listing-1';

/// A stored value as LocalStore writes it, saved [age] ago.
String _entry(Map<String, Object?> value, {Duration age = Duration.zero}) =>
    jsonEncode({'savedAt': DateTime.now().subtract(age).millisecondsSinceEpoch, 'value': value});

/// The app's own keys on the device.
Future<Set<String>> _keys() async =>
    (await SharedPreferences.getInstance()).getKeys().where((k) => k.startsWith('v1/')).toSet();

Future<Map<String, dynamic>> _stored(String key) async =>
    jsonDecode((await SharedPreferences.getInstance()).getString(key)!) as Map<String, dynamic>;

/// Every uid is a student of its own.
class _Users extends FakeUserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(UserProfile(
        id: uid,
        name: 'Student $uid',
        email: '$uid@example.com',
        role: UserRole.student,
        phone: '',
        favorites: const [],
      ));
}

/// Deleting the account ends the session, as Firebase does.
class _Auth extends FakeAuthRepository {
  int deleted = 0;

  @override
  Future<void> deleteAccount() async {
    deleted++;
    emitUid(null);
  }
}

/// A booking repository that fails, or answers only when [gate] completes.
class _Bookings extends FakeBookingRepository {
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<String> create(Booking booking) async {
    if (fail) throw StateError('unavailable');
    await gate?.future;
    return super.create(booking);
  }
}

class _Reviews extends FakeReviewRepository {
  bool fail = false;

  @override
  Future<void> add(Review review) async {
    if (fail) throw StateError('unavailable');
    await super.add(review);
  }
}

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

/// The booking and review screens behind a router, signed in as [uid].
class _Screens {
  _Screens(this.services, this.router);

  final UniStayServices services;
  final GoRouter router;

  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await _frames(tester);
  }
}

Future<_Screens> _open(
  WidgetTester tester,
  String location, {
  String uid = 'student-1',
  _Bookings? bookings,
  _Reviews? reviews,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = buildServices(
    users: _Users(),
    properties: FakePropertyRepository(listings: [sampleListing(), sampleListing(id: 'listing-2')]),
    bookings: bookings ?? _Bookings(),
    reviews: reviews ?? _Reviews(),
  );
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users, local: services.local);
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, __) => const Scaffold()),
      GoRoute(
        path: '/property/:id/book',
        builder: (_, s) => BookingScreen(propertyId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/property/:id/reviews',
        builder: (_, s) => ReviewsScreen(propertyId: s.pathParameters['id']!),
      ),
      GoRoute(path: StudentRoutes.myBookings, builder: (_, __) => const Scaffold()),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await session.close();
  });
  auth.emitUid(uid);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
  final screens = _Screens(services, router);
  await screens.go(tester, location);
  return screens;
}

String _fieldText(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('filters and the comparison', () {
    Future<(FakeAuthRepository, SessionCubit, LocalStore)> signedIn(String uid) async {
      final auth = FakeAuthRepository();
      final local = LocalStore();
      final session = SessionCubit(auth: auth, users: _Users(), local: local);
      addTearDown(session.close);
      auth.emitUid(uid);
      await _settle();
      return (auth, session, local);
    }

    (SearchCubit, CompareCubit) cubits(SessionCubit session, LocalStore local) {
      final search = SearchCubit(session: session, local: local);
      final compare = CompareCubit(session: session, local: local);
      addTearDown(search.close);
      addTearDown(compare.close);
      return (search, compare);
    }

    test('come back when the app starts again; the search text does not', () async {
      final (_, session, local) = await signedIn('first');
      final (search, compare) = cubits(session, local);
      await _settle();
      search
        ..setQuery('studio')
        ..updateFilters((f) => f.copyWith(maxRent: 5000, sortBy: SortBy.priceAsc));
      compare
        ..toggle('p1')
        ..toggle('p2');
      await _settle();

      final (again, compared) = cubits(session, LocalStore());
      await _settle();

      expect(again.state.filters.maxRent, 5000);
      expect(again.state.filters.sortBy, SortBy.priceAsc);
      expect(again.state.query, '');
      expect(compared.state, ['p1', 'p2']);
      expect(await _keys(), {'v1/first/search', 'v1/first/compare'});
    });

    test('resetting the filters and emptying the comparison are remembered too', () async {
      final (_, session, local) = await signedIn('first');
      final (search, compare) = cubits(session, local);
      await _settle();
      search.updateFilters((f) => f.copyWith(maxRent: 5000));
      compare.toggle('p1');
      search.resetFilters();
      compare.toggle('p1');
      await _settle();

      final (again, compared) = cubits(session, local);
      await _settle();

      expect(again.state.filters.maxRent, FilterState.rentSliderMax);
      expect(compared.state, isEmpty);
    });

    test('a change made before the saved ones are read stands', () async {
      SharedPreferences.setMockInitialValues({
        'v1/first/search': _entry(const FilterState(maxRent: 5000).toMap()),
        'v1/first/compare': _entry({
          'ids': ['old']
        }),
      });
      final (_, session, local) = await signedIn('first');
      final (search, compare) = cubits(session, local);
      search.updateFilters((f) => f.copyWith(maxRent: 7000));
      compare.toggle('new');
      await _settle();

      expect(search.state.filters.maxRent, 7000);
      expect(compare.state, ['new']);
    });

    test('another account never sees them, and signing out removes them', () async {
      final (auth, session, local) = await signedIn('first');
      final (search, compare) = cubits(session, local);
      await _settle();
      search.updateFilters((f) => f.copyWith(maxRent: 5000));
      compare.toggle('p1');
      await _settle();

      await UniStayActions(buildServices(auth: auth)).signOut();
      await _settle();

      expect(await _keys(), isEmpty);
      expect(search.state.filters.maxRent, FilterState.rentSliderMax);
      expect(compare.state, isEmpty);

      auth.emitUid('second');
      await _settle();

      expect(search.state.filters.maxRent, FilterState.rentSliderMax);
      expect(compare.state, isEmpty);
    });

    test('what an account left behind without signing out is not shown to the next', () async {
      SharedPreferences.setMockInitialValues({
        'v1/first/search': _entry(const FilterState(maxRent: 5000).toMap()),
        'v1/first/compare': _entry({
          'ids': ['p1']
        }),
        'v1/first/draft/booking/listing-1': _entry({'notes': 'private'}),
      });
      final (_, session, local) = await signedIn('second');
      final (search, compare) = cubits(session, local);
      await _settle();

      expect(search.state.filters.maxRent, FilterState.rentSliderMax);
      expect(compare.state, isEmpty);
      expect(await _keys(), isEmpty);
    });

    test('a stored comparison never exceeds three listings', () async {
      SharedPreferences.setMockInitialValues({
        'v1/first/compare': _entry({
          'ids': ['a', 'a', 4, 'b', 'c', 'd']
        }),
      });
      final (_, session, local) = await signedIn('first');
      final (_, compare) = cubits(session, local);
      await _settle();

      expect(compare.state, ['a', 'b', 'c']);
    });
  });

  group('the booking note', () {
    final book = StudentRoutes.booking('listing-1');

    testWidgets('is still there after leaving the form, for that listing only', (tester) async {
      final screens = await _open(tester, book);
      await tester.enterText(find.byType(TextField), 'Is the room quiet?');
      await _frames(tester);

      await screens.go(tester, '/start');
      await screens.go(tester, StudentRoutes.booking('listing-2'));
      expect(_fieldText(tester), '');

      await screens.go(tester, '/start');
      await screens.go(tester, book);
      expect(_fieldText(tester), 'Is the room quiet?');
      expect(await _keys(), {_noteKey});
    });

    testWidgets('is removed once the request is sent', (tester) async {
      final bookings = _Bookings();
      final screens = await _open(tester, book, bookings: bookings);
      await tester.enterText(find.byType(TextField), 'See you then');
      await _frames(tester);

      await tester.tap(find.text(_l.bookingConfirmVisit));
      await _frames(tester);

      expect(bookings.created.single.notes, 'See you then');
      expect(await _keys(), isEmpty);
      await screens.go(tester, book);
      expect(_fieldText(tester), '');
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('is removed when the request goes through after the form was left', (tester) async {
      final bookings = _Bookings()..gate = Completer<void>();
      final screens = await _open(tester, book, bookings: bookings);
      await tester.enterText(find.byType(TextField), 'See you then');
      await _frames(tester);
      await tester.tap(find.text(_l.bookingConfirmVisit));
      await _frames(tester);
      await screens.go(tester, '/start');
      expect(await _keys(), {_noteKey});

      bookings.gate!.complete();
      await _frames(tester);

      expect(await _keys(), isEmpty);
    });

    testWidgets('is kept when the request fails', (tester) async {
      await _open(tester, book, bookings: _Bookings()..fail = true);
      await tester.enterText(find.byType(TextField), 'See you then');
      await _frames(tester);

      await tester.tap(find.text(_l.bookingConfirmVisit));
      await _frames(tester);

      expect(find.text(_l.bookingSendFailed), findsOneWidget);
      expect(await _keys(), {_noteKey});
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('is removed when the field is emptied', (tester) async {
      await _open(tester, book);
      await tester.enterText(find.byType(TextField), 'Hello');
      await _frames(tester);
      await tester.enterText(find.byType(TextField), '');
      await _frames(tester);

      expect(await _keys(), isEmpty);
    });

    testWidgets('comes back within 14 days, without starting them again', (tester) async {
      final saved = _entry({'notes': 'Almost two weeks old'}, age: const Duration(days: 13));
      SharedPreferences.setMockInitialValues({_noteKey: saved});

      await _open(tester, book);
      // Moving the cursor changes nothing.
      await tester.tap(find.byType(TextField));
      await _frames(tester);

      expect(_fieldText(tester), 'Almost two weeks old');
      expect(await _stored(_noteKey), jsonDecode(saved));
    });

    testWidgets('is discarded after 14 days', (tester) async {
      SharedPreferences.setMockInitialValues(
          {_noteKey: _entry({'notes': 'Stale'}, age: const Duration(days: 15))});

      await _open(tester, book);

      expect(_fieldText(tester), '');
      expect(await _keys(), isEmpty);
    });

    testWidgets('is not shown to another account', (tester) async {
      SharedPreferences.setMockInitialValues({_noteKey: _entry({'notes': 'Private'})});

      await _open(tester, book, uid: 'student-2');

      expect(_fieldText(tester), '');
      expect(await _keys(), isEmpty);
    });
  });

  group('the review', () {
    const reviews = '/property/listing-1/reviews';

    Future<void> write(WidgetTester tester) async {
      await tester.tap(find.text(_l.reviewWrite));
      await _frames(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(5, 5));
      await _frames(tester);
      expect(find.text(_l.reviewPublish), findsNothing);
    }

    /// The first picker is the overall rating, the next six the categories.
    Future<void> rate(WidgetTester tester, int picker, int stars) async {
      await tester.tap(find.byTooltip(_l.reviewStars(stars)).at(picker));
      await _frames(tester);
    }

    testWidgets('comes back with its stars after the form is closed, and goes once published', (tester) async {
      final repository = _Reviews();
      await _open(tester, reviews, reviews: repository);
      await write(tester);
      await rate(tester, 0, 3);
      await rate(tester, 2, 1);
      await tester.enterText(find.byType(TextField), 'Clean, but noisy.');
      await _frames(tester);
      await close(tester);
      expect(await _keys(), {_reviewKey});

      await write(tester);
      expect(_fieldText(tester), 'Clean, but noisy.');
      await tester.tap(find.widgetWithText(PrimaryButton, _l.reviewPublish));
      await _frames(tester);

      final review = repository.added.single;
      expect(review.rating, 3);
      expect(review.comment, 'Clean, but noisy.');
      expect(review.categories.cleanliness, 1);
      // A category left alone follows the overall rating.
      expect(review.categories.security, 3);
      expect(await _keys(), isEmpty);
      await tester.pump(const Duration(seconds: 6));
      await write(tester);
      expect(_fieldText(tester), '');
    });

    testWidgets('is kept when publishing fails', (tester) async {
      await _open(tester, reviews, reviews: _Reviews()..fail = true);
      await write(tester);
      await tester.enterText(find.byType(TextField), 'Good');
      await _frames(tester);

      await tester.tap(find.widgetWithText(PrimaryButton, _l.reviewPublish));
      await _frames(tester);

      expect(find.text(_l.reviewPublishFailed), findsOneWidget);
      expect(await _keys(), {_reviewKey});
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a form that is only opened leaves no draft', (tester) async {
      await _open(tester, reviews);
      await write(tester);
      await tester.tap(find.byType(TextField));
      await _frames(tester);
      await close(tester);

      expect(await _keys(), isEmpty);
    });

    testWidgets('is discarded after 14 days', (tester) async {
      SharedPreferences.setMockInitialValues({
        _reviewKey: _entry({'stars': 2, 'comment': 'Stale'}, age: const Duration(days: 15)),
      });
      await _open(tester, reviews);
      await write(tester);

      expect(_fieldText(tester), '');
      expect(await _keys(), isEmpty);
    });

    testWidgets('a draft with values that no longer fit opens a usable form', (tester) async {
      SharedPreferences.setMockInitialValues({
        _reviewKey: _entry({
          'stars': 40,
          'categories': [1, 2],
          'comment': 'Kept'
        }),
      });
      final repository = _Reviews();
      await _open(tester, reviews, reviews: repository);
      await write(tester);
      await tester.tap(find.widgetWithText(PrimaryButton, _l.reviewPublish));
      await _frames(tester);

      expect(repository.added.single.rating, 5);
      expect(repository.added.single.comment, 'Kept');
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('in the app', () {
    /// The student app, signed in, on the profile page, with data saved on the device.
    Future<_Auth> openProfile(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'v1/student-1/search': _entry(const FilterState(maxRent: 5000).toMap()),
        'v1/student-1/compare': _entry({
          'ids': ['listing-1']
        }),
        _noteKey: _entry({'notes': 'Hello'}),
        _reviewKey: _entry({'comment': 'Hi'}),
      });
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The test font is far wider than the app's.
      tester.platformDispatcher.textScaleFactorTestValue = 0.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final auth = _Auth();
      final services = buildServices(
        auth: auth,
        users: FakeUserRepository(profile: studentProfile),
        notifications: _Notifications(),
      );
      late GoRouter router;
      await tester.pumpWidget(UniStayAppRoot(
        services: services,
        role: UserRole.student,
        title: 'UniStay',
        routerBuilder: (session) => router = buildStudentRouter(session),
        extraProviders: (session, s) => [
          BlocProvider<HomeFeedCubit>(create: (_) => HomeFeedCubit(session: session, properties: s.properties)),
          BlocProvider<StudentBookingsCubit>(
              create: (_) => StudentBookingsCubit(session: session, bookings: s.bookings)),
          BlocProvider<SearchCubit>(create: (_) => SearchCubit(session: session, local: s.local)),
          BlocProvider<SearchResultsCubit>(
              create: (ctx) => SearchResultsCubit(search: ctx.read<SearchCubit>(), properties: s.properties)),
          BlocProvider<CompareCubit>(create: (_) => CompareCubit(session: session, local: s.local)),
          BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit(session: session, local: s.local)),
        ],
      ));
      auth.emitUid(studentProfile.id);
      await _frames(tester);
      expect(await _keys(), hasLength(4));
      router.go(SharedRoutes.profile);
      await _frames(tester);
      return auth;
    }

    testWidgets('logging out removes everything saved for the account', (tester) async {
      await openProfile(tester);

      await tester.tap(find.text(_l.profileLogout));
      await _frames(tester);

      expect(await _keys(), isEmpty);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('deleting the account removes it too', (tester) async {
      final auth = await openProfile(tester);

      await tester.tap(find.text(_l.profileDeleteAccount));
      await _frames(tester);
      await tester.tap(find.text(_l.profileDeleteAccount).last);
      await _frames(tester);

      expect(auth.deleted, 1);
      expect(await _keys(), isEmpty);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });
  });
}
