// The listing page: what the landlord wrote reads in its own direction in either language, and a
// listing too far to walk shows its distance without a walking time.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _english = 'Furnished, with air conditioning, and 24/7 building security.';
const _arabic = 'شقة مفروشة وقريبة من الجامعة.';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _pump(WidgetTester tester, String language, Map<String, Object?> changes) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final listing = Property.fromMap('listing-1', {...sampleListing().toMap(), ...changes});
  final services = buildServices(
    users: FakeUserRepository(profile: studentProfile),
    properties: FakePropertyRepository(listings: [listing]),
    chat: FakeChatRepository(),
  );
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final compare = CompareCubit();
  addTearDown(() async {
    await session.close();
    await compare.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<CompareCubit>.value(value: compare),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale(language),
          home: const PropertyDetailsScreen(propertyId: 'listing-1'),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  for (final (language, written, own, side) in [
    ('ar', _english, TextDirection.ltr, TextAlign.right),
    ('en', _arabic, TextDirection.rtl, TextAlign.left),
  ]) {
    testWidgets('in $language, the landlord\'s text reads in its own direction', (tester) async {
      await _pump(tester, language, {
        'description': written,
        'rules': [written],
      });

      final shown = tester.widgetList<Text>(find.text(written)).toList();
      expect(shown, hasLength(2));
      for (final text in shown) {
        expect(text.textDirection, own);
        expect(text.textAlign, side);
      }
    });
  }

  for (final language in ['en', 'ar']) {
    testWidgets('in $language, a far listing shows its distance and no walking time', (tester) async {
      final l = lookupAppLocalizations(Locale(language));
      await _pump(tester, language, {'distanceKm': 25.4});

      expect(find.textContaining(formatKm(25.4)), findsOneWidget);
      expect(find.text(l.walkAbout(walkingMinutes(25.4))), findsNothing);
    });

    testWidgets('in $language, a near listing shows the walking time', (tester) async {
      final l = lookupAppLocalizations(Locale(language));
      await _pump(tester, language, {'distanceKm': 0.6});

      expect(find.text(l.walkAbout(walkingMinutes(0.6))), findsOneWidget);
    });
  }
}
