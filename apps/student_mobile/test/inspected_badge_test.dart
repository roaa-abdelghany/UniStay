// An inspected listing: every card and the details page say "Inspected" with the day, and the details
// page shows the administrator's note. A listing without the mark says nothing.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/screens/saved_screens.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

const _mark = Inspection(date: '2026-11-20', note: 'Checked the rooms and the exits.', at: 1);

Property _listing(String id, {bool inspected = true, bool featured = false}) =>
    sampleListing(id: id, title: 'Flat $id', featured: featured)
        .copyWith(inspection: () => inspected ? _mark : null);

String _label(Locale locale) => inspectedText(lookupAppLocalizations(locale), _mark);

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// [screen] for a student on a phone [width] wide, tall enough to build the whole of it.
Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  required List<Property> listings,
  Locale locale = const Locale('en'),
  double textScale = 1,
  double width = 420,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ids = [for (final x in listings) x.id];
  final users = FakeUserRepository(profile: studentProfile.copyWith(favorites: ids, recentlyViewed: ids));
  final chat = FakeChatRepository();
  final services = buildServices(users: users, properties: FakePropertyRepository(listings: listings), chat: chat);
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: users);
  final search = SearchCubit();
  final feed = HomeFeedCubit(session: session, properties: services.properties);
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => screen)]);
  addTearDown(() async {
    router.dispose();
    await feed.close();
    await search.close();
    await session.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider<HomeFeedCubit>.value(value: feed),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) => CompareCubit(session: session)),
          BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// The labels of the badges inside [card].
List<String> _badges(WidgetTester tester, Finder card) => [
      for (final badge
          in tester.widgetList<InspectedBadge>(find.descendant(of: card, matching: find.byType(InspectedBadge))))
        badge.label,
    ];

Widget _cards(Property property) => Scaffold(
      body: ListView(
        children: [
          Row(children: [FeaturedPropertyCard(property: property)]),
          Row(children: [CompactPropertyCard(property: property)]),
          PropertyRowCard(property: property),
          PropertyLargeCard(property: property),
          RecommendationsSection(picks: [
            for (final x in [property, _listing('second', inspected: property.inspection != null)])
              (rec: AIRecommendation(propertyId: x.id, matchScore: 80, reason: ''), property: x),
          ]),
        ],
      ),
    );

final _cardFinders = [
  find.byType(FeaturedPropertyCard),
  find.byType(CompactPropertyCard),
  find.byType(PropertyRowCard),
  find.byType(PropertyLargeCard),
  frontCard,
];

void main() {
  for (final code in ['en', 'ar']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('every card shows the badge with the day ($code, text x$scale)', (tester) async {
        final locale = Locale(code);
        final listing = _listing('l1', featured: true);
        await _open(tester, _cards(listing),
            listings: [listing], locale: locale, textScale: scale, width: 360);

        expect(tester.takeException(), isNull);
        for (final type in _cardFinders) {
          expect(_badges(tester, type), [_label(locale)], reason: '$type');
          final card = tester.getRect(type).inflate(0.5);
          final badge = tester.getRect(find.descendant(of: type, matching: find.byType(InspectedBadge)));
          expect(card.contains(badge.topLeft) && card.contains(badge.bottomRight), isTrue, reason: '$type');
        }
        // The card behind carries it too.
        expect(_badges(tester, backCards), [_label(locale)]);
        // On the large card, where it lies on the photo, it covers neither the type nor the heart.
        Rect onLarge(Finder what) =>
            tester.getRect(find.descendant(of: find.byType(PropertyLargeCard), matching: what));
        final badge = onLarge(find.byType(InspectedBadge));
        final type = lookupAppLocalizations(locale).cardTypeGender(
            listing.type.localized(lookupAppLocalizations(locale)),
            listing.gender.localized(lookupAppLocalizations(locale)));
        expect(badge.overlaps(onLarge(find.text(type))), isFalse);
        expect(badge.overlaps(onLarge(find.byType(HeartOverlayButton))), isFalse);
      });
    }
  }

  testWidgets('a listing without the mark shows no badge on any card', (tester) async {
    final listing = _listing('l1', inspected: false, featured: true);
    await _open(tester, _cards(listing), listings: [listing]);

    expect(find.byType(PropertyLargeCard), findsOneWidget);
    expect(find.byType(InspectedBadge), findsNothing);
    expect(find.textContaining('Inspected'), findsNothing);
  });

  testWidgets('the home feed marks only the inspected listing', (tester) async {
    await _open(tester, const HomeScreen(),
        listings: [_listing('l1', featured: true), _listing('l2', inspected: false, featured: true)]);

    final featured = find.byType(FeaturedPropertyCard);
    expect(_badges(tester, featured.first), [_label(const Locale('en'))]);
    expect(_badges(tester, featured.last), isEmpty);
  });

  testWidgets('the saved and recently viewed lists show it', (tester) async {
    await _open(tester, const SavedScreen(), listings: [_listing('l1')]);
    expect(_badges(tester, find.byType(PropertyRowCard)), [_label(const Locale('en'))]);

    await _open(tester, const RecentlyViewedScreen(), listings: [_listing('l1')]);
    expect(find.text('Inspected 11/20/2026'), findsOneWidget);
  });

  for (final code in ['en', 'ar']) {
    testWidgets('the details page shows the badge and the note ($code)', (tester) async {
      final locale = Locale(code);
      await _open(tester, const PropertyDetailsScreen(propertyId: 'l1'),
          listings: [_listing('l1')], locale: locale, textScale: 2);

      expect(tester.takeException(), isNull);
      expect(find.text(_label(locale)), findsOneWidget);
      // The English note is isolated inside the Arabic sentence, to keep its punctuation in place.
      final note = isolateUserText(_mark.note, code == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      expect(find.text(lookupAppLocalizations(locale).detailInspectionNote(note)), findsOneWidget);
    });
  }

  testWidgets('the details page of a listing that was not inspected says nothing of it', (tester) async {
    await _open(tester, const PropertyDetailsScreen(propertyId: 'l1'),
        listings: [_listing('l1', inspected: false)]);

    expect(find.text('Flat l1'), findsOneWidget);
    expect(find.byType(InspectedBadge), findsNothing);
    expect(find.textContaining('Inspection'), findsNothing);
  });
}
