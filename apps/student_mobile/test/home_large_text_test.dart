// The student home at large text: the featured strip, the row cards and the university pill grow with
// their content instead of clipping it.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// Two featured listings with different badges, near the student's campus.
List<Property> _listings() => [
      sampleListing(
          id: 'l1', title: 'A very long listing title that cannot fit on one line', featured: true),
      sampleListing(id: 'l2', title: 'Flat 2', featured: true, availability: AvailabilityStatus.fullyBooked),
    ];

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

/// [screen] for a student on a 360 px wide phone, tall enough to build the whole of it.
Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  double textScale = 2,
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(360, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final users = FakeUserRepository(profile: studentProfile.copyWith(favorites: ['l1', 'l2']));
  final chat = FakeChatRepository();
  final services = buildServices(users: users, properties: FakePropertyRepository(listings: _listings()), chat: chat);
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
}

/// Every text in [box] is drawn inside it and has the height its lines need.
void _expectTextsWhole(WidgetTester tester, Finder box) {
  final bounds = tester.getRect(box).inflate(0.5);
  final texts = find.descendant(of: box, matching: find.byType(RichText));
  expect(texts, findsWidgets);
  for (final element in texts.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    final text = paragraph.text.toPlainText();
    // The unselected choices of the pill take no room and are not drawn.
    if (rect.isEmpty) continue;
    expect(bounds.contains(rect.topLeft) && bounds.contains(rect.bottomRight), isTrue,
        reason: '"$text" at $rect leaves $bounds');
    expect(paragraph.size.height, greaterThanOrEqualTo(paragraph.getMaxIntrinsicHeight(paragraph.size.width) - 0.5),
        reason: '"$text" is cut off');
  }
}

/// The price, the one thing that must never be shortened, is there in full.
void _expectPriceWhole(WidgetTester tester, Finder card) {
  final price = find.descendant(of: card, matching: find.textContaining('EGP 3,800', findRichText: true));
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: price, matching: find.byType(RichText), matchRoot: true));
  expect(paragraph.didExceedMaxLines, isFalse);
}

/// The selected university's name in the pill.
Finder _pillText(String label) => find.descendant(of: find.byType(UniversityPill), matching: find.text(label));

void main() {
  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      final name = '$language, ${dark ? 'dark' : 'light'}';
      final locale = Locale(language);
      final theme = dark ? AppTheme.dark : AppTheme.light;

      testWidgets('the featured cards grow with text at x2 ($name)', (tester) async {
        await _open(tester, const HomeScreen(), locale: locale, theme: theme);

        expect(tester.takeException(), isNull);
        final cards = find.byType(FeaturedPropertyCard);
        expect(cards, findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          expect(tester.getSize(cards.at(i)).height, greaterThan(262));
          _expectTextsWhole(tester, cards.at(i));
          _expectPriceWhole(tester, cards.at(i));
        }
        // One height for the strip, as tall as its tallest card.
        expect(tester.getSize(cards.first).height, tester.getSize(cards.last).height);
        // The next section starts below the strip.
        final nearest = find.text(lookupAppLocalizations(locale).homeNearest);
        expect(tester.getTopLeft(nearest).dy, greaterThan(tester.getBottomLeft(cards.first).dy));
      });

      testWidgets('the row cards grow with text at x2 ($name)', (tester) async {
        await _open(tester, const HomeScreen(), locale: locale, theme: theme);

        expect(tester.takeException(), isNull);
        final rows = find.byType(PropertyRowCard);
        expect(rows, findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          // The photo's 96 and the padding around it are the least a card takes.
          expect(tester.getSize(rows.at(i)).height, greaterThan(150));
          _expectTextsWhole(tester, rows.at(i));
          _expectPriceWhole(tester, rows.at(i));
        }
        expect(tester.getTopLeft(rows.last).dy, greaterThan(tester.getBottomLeft(rows.first).dy));
      });

      testWidgets('the saved listings fit with text at x2 ($name)', (tester) async {
        await _open(tester, const SavedScreen(), locale: locale, theme: theme);

        expect(tester.takeException(), isNull);
        final rows = find.byType(PropertyRowCard);
        expect(rows, findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          _expectTextsWhole(tester, rows.at(i));
        }
      });

      testWidgets('the university pill grows with text at x2 ($name)', (tester) async {
        final l = lookupAppLocalizations(locale);
        await _open(tester, const HomeScreen(), locale: locale, theme: theme);
        final context = tester.element(find.byType(HomeScreen));
        context
            .read<SearchCubit>()
            .updateFilters((f) => f.copyWith(university: Catalog.defaultUniversity));
        await _frames(tester);

        expect(tester.takeException(), isNull);
        final pill = find.byType(UniversityPill);
        expect(tester.getSize(pill).height, greaterThan(48));
        expect(_pillText(universityLabel(l, Catalog.defaultUniversity)), findsOneWidget);
        _expectTextsWhole(tester, pill);

        // The menu opens, and a choice from it shows in the pill.
        final other = universityLabel(l, Catalog.universities[1]);
        await tester.tap(pill);
        await _frames(tester);
        await tester.tap(find.text(other).last);
        await _frames(tester);
        expect(context.read<SearchCubit>().state.filters.university, Catalog.universities[1]);
        expect(_pillText(other), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('at the usual text size the row card and the pill keep their sizes', (tester) async {
    // The test font is far wider than the app's, so a smaller size stands for the usual one.
    await _open(tester, const HomeScreen(), textScale: 0.6);

    expect(tester.takeException(), isNull);
    // The 96 px photo, 10 px of padding on each side and the border.
    expect(tester.getSize(find.byType(PropertyRowCard).first).height, closeTo(116, 2.5));
    // As tall as a touch target needs, and no taller at the usual size.
    expect(tester.getSize(find.byType(UniversityPill)).height, 48);
    final card = find.byType(PropertyRowCard).first;
    final badge = find.descendant(of: card, matching: find.byType(AvailabilityBadge));
    // The badge still sits on the card's bottom edge.
    expect(tester.getBottomLeft(card).dy - tester.getBottomLeft(badge).dy, closeTo(11, 2.5));
  });
}
