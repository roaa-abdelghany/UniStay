// The apps' own routers: a signed-out visitor can open the terms from the sign-up form and come back to it,
// and sign in has no role tabs.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/router.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _frames(tester);
}

void main() {
  final apps = <(String, UserRole?)>[
    ('student', UserRole.student),
    ('landlord', UserRole.landlord),
    ('combined', null),
  ];

  for (final (name, role) in apps) {
    testWidgets('the $name app: welcome, sign up, terms, back, sign in', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuthRepository();
      final services = buildServices(auth: auth);
      late GoRouter router;
      await tester.pumpWidget(switch (role) {
        null => UniStayAppRoot.multiRole(
            services: services,
            title: 'UniStay',
            roleRouters: {
              UserRole.student: (session) => router = buildStudentRouter(session, combined: true),
              UserRole.landlord: (session) => buildLandlordRouter(session, combined: true),
            },
          ),
        _ => UniStayAppRoot(
            services: services,
            role: role,
            title: 'UniStay',
            routerBuilder: (session) => router =
                role == UserRole.student ? buildStudentRouter(session) : buildLandlordRouter(session),
          ),
      });
      auth.emitUid(null);
      await _frames(tester);
      await _tap(tester, find.text('Get Started'));
      await tester.enterText(find.byType(TextFormField).first, 'Nour Ali');
      // The form scrolls to the field being typed in; taps wait until it is still.
      await _frames(tester);
      expect(find.byType(SegmentedTabs<UserRole>), findsOneWidget);

      await _tap(tester, find.text('Terms & Privacy Policy'));

      expect(find.byType(LegalScreen), findsOneWidget);

      await _tap(tester, find.byTooltip('Back'));

      expect(find.byType(LegalScreen), findsNothing);
      expect(find.text('Nour Ali'), findsOneWidget);

      router.go(SharedRoutes.login);
      await _frames(tester);

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.byType(SegmentedTabs<UserRole>), findsNothing);
      final screen = tester.widget<AuthScreen>(find.byType(AuthScreen));
      expect(screen.role, role, reason: 'the role the screen passes to the repository');
    });
  }
}
