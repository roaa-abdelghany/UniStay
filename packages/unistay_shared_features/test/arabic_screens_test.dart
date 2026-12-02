import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

/// Latin words that may appear on the Arabic screens: the brand, the Google sign-in name, the currency code,
/// the language name shown inside the Arabic app, and the example address format.
const _allowedLatin = ['UniStay', 'Google', 'EGP', 'English', 'name@university.edu'];

final _latinWord = RegExp(r'[A-Za-z]{2,}');

/// Every text a user can read on the screen: text widgets, field labels and hints, and tooltips.
List<String> _visibleTexts(WidgetTester tester) {
  final texts = <String>[
    for (final w in tester.widgetList<Text>(find.byType(Text))) if (w.data != null) w.data!,
    for (final w in tester.widgetList<TextField>(find.byType(TextField))) ...[
      if (w.decoration?.labelText != null) w.decoration!.labelText!,
      if (w.decoration?.hintText != null) w.decoration!.hintText!,
    ],
    for (final w in tester.widgetList<Tooltip>(find.byType(Tooltip))) if (w.message != null) w.message!,
  ];
  return texts;
}

/// Latin words left in [texts] once the allowed ones are removed.
List<String> _strayLatin(List<String> texts) {
  final stray = <String>[];
  for (final text in texts) {
    var rest = text;
    for (final allowed in _allowedLatin) {
      rest = rest.replaceAll(allowed, '');
    }
    stray.addAll(_latinWord.allMatches(rest).map((m) => m.group(0)!));
  }
  return stray;
}

Future<void> _pumpArabic(WidgetTester tester, Widget screen) async {
  // Settings start in English; switching to Arabic makes the toggles and the screens use Arabic.
  final settings = SettingsCubit();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await settings.toggleLanguage();

  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: fakeServices(auth: FakeAuthRepository()),
      child: BlocProvider<SettingsCubit>.value(
        value: settings,
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: screen,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('the welcome screen in Arabic shows no stray English', (tester) async {
    await _pumpArabic(tester, const WelcomeScreen());

    expect(find.text('ابحث عن سكنك الطلابي القادم.'), findsOneWidget);
    expect(_strayLatin(_visibleTexts(tester)), isEmpty);
  });

  testWidgets('the sign-in screen in Arabic shows no stray English', (tester) async {
    await _pumpArabic(tester, const AuthScreen(mode: AuthMode.login, role: UserRole.student));

    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(_strayLatin(_visibleTexts(tester)), isEmpty);
  });

  testWidgets('the create-account screen in Arabic shows no stray English', (tester) async {
    await _pumpArabic(tester, const AuthScreen(mode: AuthMode.signup));

    expect(find.text('إنشاء حساب'), findsWidgets);
    expect(_strayLatin(_visibleTexts(tester)), isEmpty);
  });
}
