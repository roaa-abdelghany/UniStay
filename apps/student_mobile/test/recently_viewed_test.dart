// "Continue looking" on the home screen and the Recently Viewed screen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/saved_screens.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

/// Eight listings, `l1` to `l8`, titled `Flat 1` to `Flat 8`. The third is by another landlord.
List<Property> _listings() => [
      for (var i = 1; i <= 8; i++)
        sampleListing(id: 'l$i', title: 'Flat $i', landlordId: i == 3 ? 'landlord-bad' : 'landlord-1'),
    ];

List<String> _ids(int count) => [for (var i = 1; i <= count; i++) 'l$i'];

const _block = BlockedUser(id: 'landlord-bad', name: 'Blocked Landlord', createdAt: 1);

/// A profile that changes when it is written, as Firestore's does.
class _Users extends FakeUserRepository {
  _Users(this.current);

  UserProfile current;
  bool fail = false;
  final _changes = StreamController<UserProfile?>.broadcast();

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<void> saveHistory(String uid, {List<String>? recentlyViewed, List<String>? recentSearches}) async {
    if (fail) throw StateError('unavailable');
    _emit(current.copyWith(recentlyViewed: recentlyViewed, recentSearches: recentSearches));
  }

  @override
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async => _emit(current.copyWith(favorites: [
        ...current.favorites.where((id) => id != propertyId),
        if (favorite) propertyId,
      ]));

  void _emit(UserProfile next) {
    current = next;
    _changes.add(next);
  }
}

class _Properties extends FakePropertyRepository {
  _Properties(List<Property> listings) : super(listings: listings);

  bool fail = false;
  Completer<void>? gate;

  @override
  Future<List<Property>> byIds(List<String> ids) async {
    await gate?.future;
    if (fail) throw StateError('unavailable');
    return super.byIds(ids);
  }
}

/// The feed's own queries never return the listing `old`: it is reached by its id only.
class _Others extends _Properties {
  _Others(super.listings);

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async =>
      PropertyPage(items: [...listings.where((p) => p.id != 'old')], hasMore: false);

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) async =>
      [...listings.where((p) => p.id != 'old')];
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

class _App {
  _App(this.users, this.chat, this.feed);

  final _Users users;
  final FakeChatRepository chat;
  final HomeFeedCubit feed;
}

Future<_App> _open(
  WidgetTester tester,
  Widget screen, {
  List<String> viewed = const [],
  _Properties? properties,
  List<BlockedUser> blocked = const [],
  Size size = const Size(800, 2400),
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final users = _Users(studentProfile.copyWith(recentlyViewed: viewed));
  final chat = FakeChatRepository(blocked: blocked);
  final services = buildServices(users: users, properties: properties ?? _Properties(_listings()), chat: chat);
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: users);
  final search = SearchCubit();
  final feed = HomeFeedCubit(session: session, properties: services.properties);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => screen),
      GoRoute(path: StudentRoutes.recentlyViewed, builder: (_, __) => const RecentlyViewedScreen()),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await feed.close();
    await search.close();
    await session.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider<HomeFeedCubit>.value(value: feed),
          BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: theme ?? AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
  return _App(users, chat, feed);
}

/// The titles on the cards of the "Continue looking" row, in order.
List<String> _row(WidgetTester tester) => [
      for (final card in tester.widgetList<CompactPropertyCard>(find.byType(CompactPropertyCard)))
        card.property.title,
    ];

/// The card of the listing titled [title] on the Recently Viewed screen.
Finder _card(String title) => find.widgetWithText(SurfaceCard, title);

Finder _inCard(String title, Finder what) => find.descendant(of: _card(title), matching: what);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Continue looking', () {
    testWidgets('shows the latest six, newest first, between the recommendations and the lists', (tester) async {
      await _open(tester, const HomeScreen(), viewed: ['l8', 'l2', 'l5', 'l1', 'l7', 'l4', 'l6']);

      expect(_row(tester), ['Flat 8', 'Flat 2', 'Flat 5', 'Flat 1', 'Flat 7', 'Flat 4']);
      final top = tester.getTopLeft(find.text(_l.homeContinueLooking)).dy;
      expect(top, greaterThan(tester.getTopLeft(find.text(_l.homeAiRecommended)).dy));
      expect(top, lessThan(tester.getTopLeft(find.text(_l.homeNearest)).dy));
    });

    testWidgets('is absent without a history', (tester) async {
      await _open(tester, const HomeScreen());

      expect(find.text(_l.homeContinueLooking), findsNothing);
      expect(find.byType(CompactPropertyCard), findsNothing);
    });

    testWidgets('leaves out a blocked landlord until unblocked, and still shows six', (tester) async {
      final app = await _open(tester, const HomeScreen(), viewed: _ids(8), blocked: [_block]);

      expect(_row(tester), ['Flat 1', 'Flat 2', 'Flat 4', 'Flat 5', 'Flat 6', 'Flat 7']);

      await app.chat.unblock(studentProfile.id, _block.id);
      await _frames(tester);
      expect(_row(tester), contains('Flat 3'));
    });

    testWidgets('follows the history, and "See all" opens it', (tester) async {
      final app = await _open(tester, const HomeScreen(), viewed: ['l1', 'l2']);

      await app.users.saveHistory(studentProfile.id, recentlyViewed: ['l4', 'l1']);
      await _frames(tester);
      expect(_row(tester), ['Flat 4', 'Flat 1']);

      await tester.tap(find
          .descendant(
            of: find.widgetWithText(SectionHeader, _l.homeContinueLooking),
            matching: find.text(_l.commonSeeAll),
          ));
      await _frames(tester);
      expect(find.byType(RecentlyViewedScreen), findsOneWidget);
    });

    testWidgets('a listing that is gone leaves the row on the next refresh', (tester) async {
      // Not among the listings the feed itself loads: only the history knows it.
      final old = sampleListing(id: 'old', title: 'Old Flat');
      final stored = [..._listings(), old];
      final app = await _open(tester, const HomeScreen(), viewed: ['old', 'l1', 'l2'], properties: _Others(stored));
      expect(_row(tester), ['Old Flat', 'Flat 1', 'Flat 2']);

      stored.remove(old);
      await app.feed.load();
      await _frames(tester);

      expect(_row(tester), ['Flat 1', 'Flat 2']);
    });
  });

  group('Recently Viewed screen', () {
    testWidgets('removes one listing, which recommendations then stop learning from', (tester) async {
      final app = await _open(tester, const RecentlyViewedScreen(), viewed: ['l1', 'l2', 'l4']);

      await tester.tap(_inCard('Flat 2', find.byTooltip(_l.recentRemove)));
      await _frames(tester);

      expect(app.users.current.recentlyViewed, ['l1', 'l4']);
      expect(interestWeights(app.users.current, const {}).keys, ['l1', 'l4']);
      expect(find.text('Flat 2'), findsNothing);
      expect(find.text('Flat 1'), findsOneWidget);
      expect(find.text('Flat 4'), findsOneWidget);
    });

    testWidgets('clears everything only after the question is confirmed', (tester) async {
      final app = await _open(tester, const RecentlyViewedScreen(), viewed: ['l1', 'l2']);

      await tester.tap(find.text(_l.recentClearAll));
      await _frames(tester);
      expect(find.text(_l.recentClearTitle), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _frames(tester);
      expect(app.users.current.recentlyViewed, ['l1', 'l2']);
      expect(find.text('Flat 1'), findsOneWidget);

      await tester.tap(find.text(_l.recentClearAll));
      await _frames(tester);
      // The dialog's button carries the same words as the header's.
      await tester.tap(find.text(_l.recentClearAll).last);
      await _frames(tester);

      expect(app.users.current.recentlyViewed, isEmpty);
      expect(find.text(_l.recentEmpty), findsOneWidget);
      expect(find.text(_l.recentClearAll), findsNothing);
    });

    testWidgets('the heart saves and unsaves', (tester) async {
      final app = await _open(tester, const RecentlyViewedScreen(), viewed: ['l1', 'l2']);

      await tester.tap(_inCard('Flat 2', find.byTooltip(_l.commonSave)));
      await _frames(tester);
      expect(app.users.current.favorites, ['l2']);
      expect(_inCard('Flat 2', find.byIcon(Icons.favorite_rounded)), findsOneWidget);
      expect(_inCard('Flat 1', find.byIcon(Icons.favorite_rounded)), findsNothing);

      await tester.tap(_inCard('Flat 2', find.byTooltip(_l.commonRemoveFromSaved)));
      await _frames(tester);
      expect(app.users.current.favorites, isEmpty);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a change that cannot be saved says so', (tester) async {
      final app = await _open(tester, const RecentlyViewedScreen(), viewed: ['l1']);
      app.users.fail = true;

      await tester.tap(find.byTooltip(_l.recentRemove));
      await _frames(tester);

      expect(find.text(_l.recentUpdateFailed), findsOneWidget);
      expect(find.text('Flat 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('shows that it is loading', (tester) async {
      final properties = _Properties(_listings())..gate = Completer<void>();
      await _open(tester, const RecentlyViewedScreen(), viewed: ['l1'], properties: properties);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(_l.recentEmpty), findsNothing);

      properties.gate!.complete();
      await _frames(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Flat 1'), findsOneWidget);
    });

    testWidgets('shows a failure, and loads on another try', (tester) async {
      final properties = _Properties(_listings())..fail = true;
      await _open(tester, const RecentlyViewedScreen(), viewed: ['l1'], properties: properties);

      expect(find.text(_l.recentLoadFailed), findsOneWidget);
      expect(find.text(_l.recentEmpty), findsNothing);

      properties.fail = false;
      await tester.tap(find.text(_l.commonTryAgain));
      await _frames(tester);
      expect(find.text(_l.recentLoadFailed), findsNothing);
      expect(find.text('Flat 1'), findsOneWidget);
    });

    testWidgets('leaves out a blocked landlord until unblocked', (tester) async {
      final app = await _open(tester, const RecentlyViewedScreen(), viewed: ['l3', 'l1'], blocked: [_block]);

      expect(find.text('Flat 3'), findsNothing);
      expect(find.text('Flat 1'), findsOneWidget);

      await app.chat.unblock(studentProfile.id, _block.id);
      await _frames(tester);
      expect(find.text('Flat 3'), findsOneWidget);
    });

    testWidgets('with only hidden listings it reads as empty, and can still be cleared', (tester) async {
      await _open(tester, const RecentlyViewedScreen(), viewed: ['l3'], blocked: [_block]);

      expect(find.text(_l.recentEmpty), findsOneWidget);
      expect(find.text(_l.recentClearAll), findsOneWidget);
    });
  });

  group('360px wide', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final dark in [false, true]) {
        final name = '${locale.languageCode}, ${dark ? 'dark' : 'light'}';
        final l = locale.languageCode == 'ar' ? _ar : _l;

        testWidgets('Recently Viewed fits ($name)', (tester) async {
          final listings = [
            sampleListing(
                id: 'l1',
                title: 'A very long listing title that cannot fit on one line',
                availability: AvailabilityStatus.fewLeft),
          ];
          await _open(tester, const RecentlyViewedScreen(),
              viewed: ['l1'],
              properties: _Properties(listings),
              size: const Size(360, 800),
              locale: locale,
              theme: dark ? AppTheme.dark : AppTheme.light);

          expect(tester.takeException(), isNull);
          for (final finder in [find.text(l.recentClearAll), find.byTooltip(l.recentRemove)]) {
            final rect = tester.getRect(finder);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(360));
          }
          await tester.tap(find.text(l.recentClearAll));
          await _frames(tester);
          expect(tester.takeException(), isNull);
        });

        testWidgets('the Continue looking row starts at the reading edge and scrolls ($name)', (tester) async {
          // The test font is far wider than the app's, so the rest of the home screen needs smaller text.
          await _open(tester, const HomeScreen(),
              viewed: _ids(6),
              size: const Size(360, 2400),
              locale: locale,
              theme: dark ? AppTheme.dark : AppTheme.light,
              textScale: 0.6);

          expect(tester.takeException(), isNull);
          final first = tester.getRect(find.byType(CompactPropertyCard).first);
          final second = tester.getRect(find.byType(CompactPropertyCard).at(1));
          if (locale.languageCode == 'ar') {
            expect(first.right, 360 - 16);
            expect(second.right, lessThan(first.left));
          } else {
            expect(first.left, 16);
            expect(second.left, greaterThan(first.right));
          }
          final last = find.byType(CompactPropertyCard).last;
          await tester.ensureVisible(last);
          await _frames(tester);
          expect(tester.getRect(last).left, greaterThanOrEqualTo(0));
          expect(tester.getRect(last).right, lessThanOrEqualTo(360));
        });
      }
    }

    testWidgets('large text makes the cards taller instead of clipping them', (tester) async {
      await _open(tester, const Scaffold(body: Center(child: _OneCard())), textScale: 3);

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CompactPropertyCard)).height, greaterThan(180));
    });
  });
}

class _OneCard extends StatelessWidget {
  const _OneCard();

  @override
  Widget build(BuildContext context) => CompactPropertyCard(property: sampleListing());
}
