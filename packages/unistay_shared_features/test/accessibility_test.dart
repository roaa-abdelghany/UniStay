// The screens a visitor sees before signing in, on a 360 px wide phone, in English and Arabic, at
// the usual and at twice the text size: nothing overflows. At the usual size, in light and dark,
// Flutter's accessibility guidelines hold. The signed-in screens are checked in each app.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _routes = [SharedRoutes.welcome, SharedRoutes.login, SharedRoutes.signup, SharedRoutes.legal];

/// The visitor's screens. With [role] null the sign-up form offers both roles.
Future<GoRouter> _open(WidgetTester tester,
    {required Size size, double textScale = 1, bool arabic = false, bool dark = false, UserRole? role}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final services = fakeServices(auth: FakeAuthRepository());
  final session = SessionCubit(auth: services.auth, users: services.users);
  final settings = SettingsCubit();
  final router = GoRouter(
    initialLocation: SharedRoutes.welcome,
    routes: [
      GoRoute(path: SharedRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: SharedRoutes.login, builder: (_, __) => AuthScreen(mode: AuthMode.login, role: role)),
      GoRoute(path: SharedRoutes.signup, builder: (_, __) => AuthScreen(mode: AuthMode.signup, role: role)),
      GoRoute(path: SharedRoutes.legal, builder: (_, __) => const LegalScreen()),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await session.close();
    await settings.close();
  });
  if (dark != settings.state.darkMode) settings.toggleDarkMode();
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SettingsCubit>.value(value: settings),
        ],
        child: MaterialApp.router(
          locale: Locale(arabic ? 'ar' : 'en'),
          theme: dark ? AppTheme.dark : AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  return router;
}

Future<void> _go(WidgetTester tester, GoRouter router, String route) async {
  router.go(route);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final arabic in [false, true]) {
    final language = arabic ? 'Arabic' : 'English';
    for (final textScale in [1.0, 2.0]) {
      // A short phone, and one tall enough to lay out the whole of every screen.
      for (final height in [640.0, 3000.0]) {
        testWidgets('nothing overflows at 360x${height.round()}, text x$textScale, in $language', (tester) async {
          for (final role in [null, UserRole.student]) {
            final router =
                await _open(tester, size: Size(360, height), textScale: textScale, arabic: arabic, role: role);
            for (final route in _routes) {
              await _go(tester, router, route);
              expect(tester.takeException(), isNull, reason: route);
            }
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    }

    for (final dark in [false, true]) {
      testWidgets('the screens meet the accessibility guidelines, ${dark ? 'dark' : 'light'}, in $language',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final router = await _open(tester, size: const Size(360, 2000), arabic: arabic, dark: dark);
        final problems = <String>[];
        for (final route in _routes) {
          await _go(tester, router, route);
          for (final guideline in [
            androidTapTargetGuideline,
            iOSTapTargetGuideline,
            labeledTapTargetGuideline,
            textContrastGuideline,
          ]) {
            final result = await guideline.evaluate(tester);
            if (!result.passed) problems.add('$route: ${result.reason}');
          }
        }
        expect(problems.join('\n'), isEmpty);
        semantics.dispose();
      });
    }
  }
}
