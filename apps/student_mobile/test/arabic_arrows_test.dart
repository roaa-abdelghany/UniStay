// The arrows of the listing page: back, previous photo and next photo, in both reading directions.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _pump(WidgetTester tester, Locale locale) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final listing = Property.fromMap('listing-1', {
    ...sampleListing().toMap(),
    'photos': ['https://photos.test/1.jpg', 'https://photos.test/2.jpg', 'https://photos.test/3.jpg'],
  });
  final services = buildServices(
    users: FakeUserRepository(profile: studentProfile),
    properties: FakePropertyRepository(listings: [listing]),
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
          locale: locale,
          home: const PropertyDetailsScreen(propertyId: 'listing-1'),
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// The chevron of the button with [tooltip]: where it is, and whether it points left once mirrored.
({double x, bool pointsLeft}) _arrow(WidgetTester tester, String tooltip) {
  final icon = find.descendant(of: find.byTooltip(tooltip), matching: find.byType(Icon));
  final mirrored = find.descendant(of: icon, matching: find.byType(Transform)).evaluate().isNotEmpty;
  return (
    x: tester.getCenter(icon).dx,
    pointsLeft: (tester.widget<Icon>(icon).icon == Icons.chevron_left_rounded) != mirrored,
  );
}

void main() {
  for (final code in ['en', 'ar']) {
    testWidgets('each arrow sits and points towards where it goes ($code)', (tester) async {
      final rtl = code == 'ar';
      final l = lookupAppLocalizations(Locale(code));
      await _pump(tester, Locale(code));

      final back = _arrow(tester, l.commonBack);
      final previous = _arrow(tester, l.detailPrevPhoto);
      final next = _arrow(tester, l.detailNextPhoto);

      // The start side is the left in English and the right in Arabic.
      expect(back.x > 400, rtl);
      expect(back.pointsLeft, !rtl);
      expect(previous.x > 400, rtl);
      expect(previous.pointsLeft, !rtl);
      expect(next.x < 400, rtl);
      expect(next.pointsLeft, rtl);

      await tester.tap(find.byTooltip(l.detailNextPhoto));
      await _settle(tester);
      expect(find.text('2/3'), findsOneWidget);
      await tester.tap(find.byTooltip(l.detailPrevPhoto));
      await _settle(tester);
      expect(find.text('1/3'), findsOneWidget);
    });
  }
}
