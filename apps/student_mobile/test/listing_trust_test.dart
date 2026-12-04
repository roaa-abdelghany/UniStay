// The verified landlord badge on cards and the listing page, and the listing page's reply time and
// price guide, which appear only with enough behind them.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/screens/saved_screens.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/property_cards.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));

class _Users extends FakeUserRepository {
  _Users(this.reply, {List<String> favorites = const []})
      : super(profile: studentProfile.copyWith(favorites: favorites));

  final ReplyTime? reply;

  @override
  Future<ReplyTime?> replyTime(String landlordId) async => reply;
}

class _Properties extends FakePropertyRepository {
  _Properties(Property subject, this.others, {List<Property> more = const []}) : super(listings: [subject, ...more]);

  final List<Property> others;

  @override
  Future<List<Property>> comparable(Property listing) async => others;
}

List<Property> _others(int count) =>
    [for (var i = 0; i < count; i++) sampleListing(id: 'other-$i', title: 'Other $i')];

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  ReplyTime? reply,
  List<Property> others = const [],
  Property? listing,
  List<Property> more = const [],
  List<String> compared = const [],
  Locale locale = const Locale('en'),
  double textScale = 1,
  double width = 420,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final users = _Users(reply, favorites: compared);
  final chat = FakeChatRepository();
  final services = buildServices(
      users: users, chat: chat, properties: _Properties(listing ?? sampleListing(), others, more: more));
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: users);
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => screen)]);
  addTearDown(() async {
    router.dispose();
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
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: chat)),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
          BlocProvider(create: (_) {
            final compare = CompareCubit(session: session);
            compared.forEach(compare.toggle);
            return compare;
          }),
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
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

const _details = PropertyDetailsScreen(propertyId: 'listing-1');

void main() {
  testWidgets('every card of a verified landlord’s listing carries the badge, others none', (tester) async {
    for (final verified in [true, false]) {
      final listing = sampleListing().copyWith(landlordVerified: verified);
      await _pump(
        tester,
        Scaffold(
          body: ListView(
            children: [
              Row(children: [FeaturedPropertyCard(property: listing)]),
              Row(children: [CompactPropertyCard(property: listing)]),
              PropertyRowCard(property: listing),
              PropertyLargeCard(property: listing),
            ],
          ),
        ),
      );
      expect(find.text(_en.badgeVerifiedLandlord), verified ? findsNWidgets(4) : findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the recommendation cards carry the badge too', (tester) async {
    for (final verified in [true, false]) {
      final listing = sampleListing().copyWith(landlordVerified: verified);
      final pick = (
        rec: AIRecommendation(propertyId: listing.id, matchScore: 90, reason: ''),
        property: listing,
      );
      await _pump(
        tester,
        Scaffold(
          body: ListView(children: [
            RecommendationCard(pick: pick, photoHeight: 150),
            RecommendationCard(pick: pick, photoHeight: 150, front: false),
          ]),
        ),
      );
      expect(find.text(_en.badgeVerifiedLandlord), verified ? findsNWidgets(2) : findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the compare table marks the listings of verified landlords', (tester) async {
    final verified = sampleListing().copyWith(landlordVerified: true);
    final other = sampleListing(id: 'listing-2', title: 'Other place');
    await _pump(
      tester,
      const CompareScreen(),
      listing: verified,
      more: [other],
      compared: [verified.id, other.id],
    );

    expect(find.text('Other place'), findsOneWidget);
    expect(find.text(_en.badgeVerifiedLandlord), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the listing page shows the badge, the reply time and the price guide', (tester) async {
    await _pump(
      tester,
      _details,
      listing: sampleListing().copyWith(landlordVerified: true),
      reply: const ReplyTime(minutes: 100, count: 7),
      others: _others(6),
    );

    expect(find.text(_en.badgeVerifiedLandlord), findsOneWidget);
    expect(find.text(_en.replyWithinHours(2)), findsOneWidget);
    expect(find.text(_en.priceGuideTypical(formatEgp(3800))), findsOneWidget);
    expect(find.text(_en.priceGuideArea(6, 'Al-Hosary')), findsOneWidget);
  });

  testWidgets('with too little to say, it shows none of them', (tester) async {
    await _pump(tester, _details, others: _others(4));

    expect(find.text(_en.badgeVerifiedLandlord), findsNothing);
    expect(find.textContaining('Usually replies'), findsNothing);
    expect(find.byKey(const Key('price-guide')), findsNothing);
  });

  testWidgets('all of it fits a narrow screen with large text, in Arabic', (tester) async {
    await _pump(
      tester,
      _details,
      listing: sampleListing().copyWith(landlordVerified: true),
      reply: const ReplyTime(minutes: 5000, count: 7),
      others: _others(6),
      locale: const Locale('ar'),
      textScale: 2,
      width: 360,
    );

    expect(find.byKey(const Key('price-guide')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
