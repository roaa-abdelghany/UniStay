import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

Future<List<Uri>> _pump(WidgetTester tester, String phone, {bool launches = true}) async {
  final opened = <Uri>[];
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: PhoneButtons(
        phone: phone,
        message: 'Hello "there"',
        launch: (uri) async {
          opened.add(uri);
          return launches;
        },
      ),
    ),
  ));
  return opened;
}

void main() {
  final call = find.byKey(const Key('phone-call'));
  final whatsApp = find.byKey(const Key('phone-whatsapp'));

  testWidgets('call opens tel: with the digits only', (tester) async {
    final opened = await _pump(tester, '010 1234-5678');
    await tester.tap(call);
    await tester.pump();
    expect(opened.single.scheme, 'tel');
    expect(opened.single.path, '01012345678');
  });

  testWidgets('WhatsApp opens wa.me with the message', (tester) async {
    final opened = await _pump(tester, '+20 101 234 5678');
    await tester.tap(whatsApp);
    await tester.pump();
    expect(opened.single.host, 'wa.me');
    expect(opened.single.path, '/201012345678');
    expect(opened.single.queryParameters['text'], 'Hello "there"');
  });

  testWidgets('a landline can be called but has no WhatsApp; no number shows nothing', (tester) async {
    await _pump(tester, '0225551234');
    expect(call, findsOneWidget);
    expect(whatsApp, findsNothing);

    await _pump(tester, '  ');
    expect(call, findsNothing);
    expect(whatsApp, findsNothing);
  });

  testWidgets('says so when the app cannot be opened', (tester) async {
    await _pump(tester, '01012345678', launches: false);
    await tester.tap(whatsApp);
    await tester.pump();
    expect(find.text(lookupAppLocalizations(const Locale('en')).contactWhatsAppFailed), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}
