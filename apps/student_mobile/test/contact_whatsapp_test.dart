// The WhatsApp choice among the ways to reach a landlord: locked like Call before an accepted visit,
// opening a wa.me chat with the listing named afterwards, and absent when WhatsApp cannot be reached.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/widgets/contact_choices.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

class _Contacts implements LandlordContactRepository {
  @override
  Future<String?> email(String propertyId) async => '';
}

AppLocalizations _l(String code) => lookupAppLocalizations(Locale(code));

/// Shows the choices for a listing whose number may be read as [phone] (`null`: it may not).
Future<List<Uri>> _pump(
  WidgetTester tester, {
  required String? phone,
  bool launches = true,
  String locale = 'en',
  double textScale = 1,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <Uri>[];
  final services = buildServices(landlordContact: _Contacts());
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ContactChoices(
              property: sampleListing(title: 'Sunny "Flat" & Co'),
              phone: phone,
              phoneKnown: true,
              onChat: () {},
              onCall: (_) {},
              launch: (uri) async {
                opened.add(uri);
                return launches;
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return opened;
}

void main() {
  final whatsApp = find.byKey(const Key('contact-whatsapp'));

  testWidgets('is offered locked before an accepted visit, and tapping it says why', (tester) async {
    final opened = await _pump(tester, phone: null);

    expect(whatsApp, findsOneWidget);
    expect(find.descendant(of: whatsApp, matching: find.byIcon(Icons.lock_outline_rounded)), findsOneWidget);
    await tester.tap(whatsApp);
    await tester.pump();
    expect(find.text(_l('en').contactLocked), findsOneWidget);
    expect(opened, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('opens a wa.me chat with the listing named once the number may be read', (tester) async {
    final opened = await _pump(tester, phone: '010 1234 5678');

    expect(find.descendant(of: whatsApp, matching: find.byIcon(Icons.perm_phone_msg_outlined)), findsOneWidget);
    await tester.tap(whatsApp);
    await tester.pump();

    expect(opened, hasLength(1));
    expect(opened.single.host, 'wa.me');
    expect(opened.single.path, '/201012345678');
    expect(opened.single.queryParameters['text'], _l('en').contactWhatsAppMessage('Sunny "Flat" & Co'));
    expect(opened.single.toString(), isNot(contains(' ')));
  });

  testWidgets('says so when WhatsApp cannot be opened', (tester) async {
    await _pump(tester, phone: '01012345678', launches: false);

    await tester.tap(whatsApp);
    await tester.pump();
    expect(find.text(_l('en').contactWhatsAppFailed), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('is not offered for a landline or when the landlord added no number', (tester) async {
    await _pump(tester, phone: '0225551234');
    expect(whatsApp, findsNothing);
    expect(find.byKey(const Key('contact-call')), findsOneWidget, reason: 'a landline can still be called');

    await _pump(tester, phone: '');
    expect(whatsApp, findsNothing);
  });

  for (final locale in ['en', 'ar']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('the four choices fit at 360 px, text x$scale, $locale', (tester) async {
        await _pump(tester, phone: null, locale: locale, textScale: scale);

        expect(tester.takeException(), isNull);
        for (final key in ['contact-chat', 'contact-whatsapp', 'contact-email', 'contact-call']) {
          final box = tester.getRect(find.byKey(Key(key)));
          expect(box.left, greaterThanOrEqualTo(0), reason: key);
          expect(box.right, lessThanOrEqualTo(360), reason: key);
          expect(box.height, greaterThanOrEqualTo(48), reason: '$key is a tap target');
        }
        expect(find.text(_l(locale).contactWhatsApp), findsOneWidget);
      });
    }
  }
}
