// The recommendations on the home screen, the "Why these?" sheet and the price line of the details
// page, at 360px and with large text.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:student_mobile/widgets/recommendation_deck.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

/// A student for whom every sample listing has more than three things going for it.
final _student = studentProfile.copyWith(
  university: '6th of October University',
  budget: 9000,
  preferredType: PropertyType.privateRoom,
);

/// `l1` to `l[count]`, titled `Flat 1` onwards, each by another landlord.
List<Property> _listings(int count, {String? title}) => [
      for (var i = 1; i <= count; i++)
        sampleListing(id: 'l$i', title: title == null ? 'Flat $i' : '$title $i', landlordId: 'landlord-$i'),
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
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async {
    current = current.copyWith(favorites: [
      ...current.favorites.where((id) => id != propertyId),
      if (favorite) propertyId,
    ]);
    _changes.add(current);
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

Future<_Users> _open(
  WidgetTester tester,
  Widget screen, {
  List<Property> listings = const [],
  Size size = const Size(360, 800),
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final users = _Users(_student);
  final services = buildServices(users: users, properties: FakePropertyRepository(listings: listings));
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: users);
  final search = SearchCubit();
  final feed = HomeFeedCubit(session: session, properties: services.properties);
  addTearDown(() async {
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
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: theme ?? AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ),
  );
  await _frames(tester);
  return users;
}

/// The section alone, as it stands on the home screen, fed with [count] real recommendations.
Widget _section(List<Property> listings, int count) => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: RecommendationsSection(
          picks: [
            for (final rec in computeRecommendations(_student, listings, limit: count))
              (rec: rec, property: listings.firstWhere((x) => x.id == rec.propertyId)),
          ],
        ),
      ),
    );

/// Every text and button under [card] lies inside it, and inside the 360px screen.
void _expectInside(WidgetTester tester, Finder card) {
  final box = tester.getRect(card).inflate(0.5);
  expect(box.left, greaterThanOrEqualTo(0));
  expect(box.right, lessThanOrEqualTo(360.5));
  for (final element in find.descendant(of: card, matching: find.byType(RichText)).evaluate()) {
    final render = element.renderObject! as RenderBox;
    final rect = render.localToGlobal(Offset.zero) & render.size;
    final text = (element.widget as RichText).text.toPlainText();
    expect(box.contains(rect.topLeft) && box.contains(rect.bottomRight), isTrue, reason: '"$text" $rect in $box');
    // No box around the text is shorter than the text needs.
    expect(render.size.height, greaterThanOrEqualTo(render.getMinIntrinsicHeight(render.size.width) - 0.5),
        reason: '"$text" is clipped');
  }
}

double _heartScale(WidgetTester tester, Finder card) {
  final heart = find.descendant(of: card, matching: find.byIcon(Icons.favorite_rounded));
  return tester.widget<ScaleTransition>(find.ancestor(of: heart, matching: find.byType(ScaleTransition)).first)
      .scale
      .value;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the section at 360px', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final textScale in const [1.0, 2.0, 3.0]) {
        for (final count in const [1, 2, 5]) {
          testWidgets('fits $count recommendations (${locale.languageCode}, text x$textScale)', (tester) async {
            final l = locale.languageCode == 'ar' ? _ar : _l;
            final listings = _listings(count, title: 'A long listing title near the campus gates');
            await _open(tester, _section(listings, count),
                listings: listings, size: const Size(360, 700), locale: locale, textScale: textScale);

            expect(tester.takeException(), isNull);
            // One card in front, with up to three drawn behind it, however many there are.
            expect(frontCard, findsOneWidget);
            expect(backCards, findsNWidgets(count.clamp(1, 4) - 1));
            _expectInside(tester, frontCard);
            for (var i = 0; i < count.clamp(1, 4) - 1; i++) {
              final behind = tester.getRect(backCards.at(i));
              expect(behind.left, greaterThanOrEqualTo(0));
              expect(behind.right, lessThanOrEqualTo(360.5));
            }

            final best = tester.widget<RecommendationCard>(frontCard).pick;
            Finder inBest(Finder what) => find.descendant(of: frontCard, matching: what);
            // Three reasons, each on a chip of its own.
            expect(best.rec.reasons, hasLength(3));
            for (final reason in best.rec.reasons) {
              expect(inBest(find.widgetWithText(Pill, recommendationReasonLabel(l, reason))), findsOneWidget);
            }
            expect(inBest(find.text(l.homeMatchScore(best.rec.matchScore))), findsOneWidget);
            // The distance comes with an approximate walking time.
            expect(inBest(find.text(distanceText(l, 0.6))), findsOneWidget);
            expect(inBest(find.text(l.commonNew)), findsOneWidget);
            expect(inBest(find.textContaining(formatEgp(3800), findRichText: true)), findsOneWidget);
            expect(inBest(find.byTooltip(l.commonSave)), findsOneWidget);

            // The heart is at the end side of the photo.
            final heart = tester.getCenter(inBest(find.byTooltip(l.commonSave))).dx;
            expect(heart < 180, locale.languageCode == 'ar');

            expect(find.text(l.homeAiRecommended), findsOneWidget);
            expect(find.text(l.recWhy), findsOneWidget);
          });
        }

        testWidgets('"Why these?" explains itself (${locale.languageCode}, text x$textScale)', (tester) async {
          final l = locale.languageCode == 'ar' ? _ar : _l;
          final listings = _listings(2);
          await _open(tester, _section(listings, 2),
              listings: listings, size: const Size(360, 640), locale: locale, textScale: textScale);

          await tester.ensureVisible(find.text(l.recWhy));
          await tester.tap(find.text(l.recWhy));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          for (final line in [
            l.recWhyIntro,
            l.recWhyViews,
            l.recWhySaves,
            l.recWhyRequests,
            l.recWhySearches,
            l.recWhyBudget,
            l.recWhyCampus,
            l.recWhyNote,
          ]) {
            await tester.ensureVisible(find.text(line));
            await tester.pumpAndSettle();
            expect(find.text(line).hitTestable(at: const Alignment(0, -0.9)), findsOneWidget, reason: line);
            final rect = tester.getRect(find.text(line));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(360));
          }
          // The end of the last line can be scrolled to.
          final sheet = find.ancestor(of: find.text(l.recWhyNote), matching: find.byType(SingleChildScrollView)).first;
          await tester.drag(sheet, const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(find.text(l.recWhyNote).hitTestable(at: const Alignment(0, 0.9)), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byIcon(Icons.close_rounded));
          await tester.pumpAndSettle();
          expect(find.text(l.recWhyIntro), findsNothing);
        });
      }
    }

    testWidgets('is nothing without recommendations', (tester) async {
      await _open(tester, _section(const [], 3));

      expect(tester.takeException(), isNull);
      expect(find.text(_l.homeAiRecommended), findsNothing);
      expect(frontCard, findsNothing);
    });

    testWidgets('grows with the text instead of clipping it', (tester) async {
      final listings = _listings(2);
      await _open(tester, _section(listings, 2), listings: listings);
      final usual = tester.getSize(frontCard).height;

      await _open(tester, _section(listings, 2), listings: listings, textScale: 2);

      expect(tester.getSize(frontCard).height, greaterThan(usual));
      // The ones behind are no taller than the one in front.
      expect(tester.getSize(backCards).height, tester.getSize(frontCard).height);
    });

    testWidgets('a wide screen does not make the photo huge', (tester) async {
      final listings = _listings(1);
      await _open(tester, _section(listings, 1), listings: listings, size: const Size(1600, 900));

      final photo = find.descendant(of: frontCard, matching: find.byType(NetImage));
      expect(tester.getSize(photo).height, 240);
      // The deck keeps a card's width.
      expect(tester.getSize(frontCard).width, RecommendationDeck.maxWidth - RecommendationDeck.room);
    });
  });

  group('on the home screen', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final dark in [false, true]) {
        testWidgets('shows the best match in front of the next ones (${locale.languageCode}, ${dark ? 'dark' : 'light'})',
            (tester) async {
          // The test font is far wider than the app's, so the rest of the home screen needs smaller text.
          await _open(tester, const HomeScreen(),
              listings: _listings(5),
              size: const Size(360, 2400),
              locale: locale,
              theme: dark ? AppTheme.dark : AppTheme.light,
              textScale: 0.6);

          expect(tester.takeException(), isNull);
          expect(frontCard, findsOneWidget);
          expect(backCards, findsNWidgets(3));
          // The best match first.
          final recs = computeRecommendations(_student, _listings(5), limit: 5, page: 3);
          expect(deckTitles(tester), [for (final r in recs) 'Flat ${r.propertyId.substring(1)}']);
          expect(frontTitle(tester), deckTitles(tester).first);
        });
      }
    }

    for (final reduceMotion in [false, true]) {
      final motion = reduceMotion ? 'with reduced motion, without moving' : 'with a pop';

      testWidgets('saving the best match fills its heart $motion, and the card stays', (tester) async {
        final users = await _open(tester, const HomeScreen(),
            listings: _listings(5), size: const Size(360, 2400), textScale: 0.6, reduceMotion: reduceMotion);
        final before = deckTitles(tester);
        final best = frontCard;
        final id = tester.widget<RecommendationCard>(best).pick.property.id;

        await tester.tap(find.descendant(of: best, matching: find.byTooltip(_l.commonSave)));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 110));

        expect(_heartScale(tester, best), reduceMotion ? 1.0 : greaterThan(1.15));
        await _frames(tester);
        expect(_heartScale(tester, best), 1.0);
        expect(users.current.favorites, [id]);
        expect(deckTitles(tester), before);

        // And back.
        await tester.tap(find.descendant(of: best, matching: find.byTooltip(_l.commonRemoveFromSaved)));
        await _frames(tester);
        expect(users.current.favorites, isEmpty);
        expect(deckTitles(tester), before);
        await tester.pump(const Duration(seconds: 6));
      });
    }

    testWidgets('a saved card keeps its place until the feed is refreshed', (tester) async {
      final users = await _open(tester, const HomeScreen(),
          listings: _listings(5), size: const Size(360, 2400), textScale: 0.6);
      final before = deckTitles(tester);
      final id = tester.widget<RecommendationCard>(frontCard).pick.property.id;

      await tester.tap(find.descendant(of: frontCard, matching: find.byTooltip(_l.commonSave)));
      await _frames(tester);

      expect(users.current.favorites, [id]);
      expect(deckTitles(tester), before);

      // Saved listings are recommended after the others.
      final refresh = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
      await _frames(tester);
      await refresh;
      await _frames(tester);
      expect(deckTitles(tester).last, before.first);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a listing saved elsewhere gives its place away at once', (tester) async {
      final users = await _open(tester, const HomeScreen(),
          listings: _listings(5), size: const Size(360, 2400), textScale: 0.6);
      final best = tester.widget<RecommendationCard>(frontCard).pick.property;

      await users.setFavorite(studentProfile.id, best.id, true);
      await _frames(tester);

      expect(frontTitle(tester), isNot(best.title));
      expect(deckTitles(tester).last, best.title);
    });
  });

  group('the details page at 360px', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final textScale in const [0.6, 1.0, 1.3, 2.0]) {
        testWidgets('the price and availability fit (${locale.languageCode}, text x$textScale)', (tester) async {
          final l = locale.languageCode == 'ar' ? _ar : _l;
          final listing = Property.fromMap('l1', {
            ...sampleListing(id: 'l1', availability: AvailabilityStatus.fewLeft).toMap(),
            'monthlyRent': 128500,
          });
          await _open(tester, const PropertyDetailsScreen(propertyId: 'l1'),
              listings: [listing], size: const Size(360, 2400), locale: locale, textScale: textScale);

          expect(tester.takeException(), isNull);
          final price = find.byWidgetPredicate((w) => w is PriceText && w.fontSize == 20);
          final badge = find.byType(AvailabilityBadge);
          expect(find.descendant(of: badge, matching: find.text(l.availabilityFewLeft)), findsOneWidget);
          for (final finder in [price, badge]) {
            final rect = tester.getRect(finder);
            expect(rect.left, greaterThanOrEqualTo(20));
            expect(rect.right, lessThanOrEqualTo(340));
          }
          expect(tester.getRect(price).overlaps(tester.getRect(badge)), isFalse);
          // The whole price is shown, over more lines if need be.
          final text = tester.widget<RichText>(find.descendant(of: price, matching: find.byType(RichText)));
          expect(text.maxLines, isNull);
        });
      }
    }
  });
}
