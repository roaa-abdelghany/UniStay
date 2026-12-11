import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

Future<BuildContext> _pump(WidgetTester tester, {VoidCallback? behind}) async {
  late BuildContext context;
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(builder: (c) {
        context = c;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: behind,
          child: const SizedBox.expand(),
        );
      }),
    ),
  ));
  return context;
}

void main() {
  testWidgets('a toast with something to open is tapped, once, and goes', (tester) async {
    var opened = 0;
    var behind = 0;
    final context = await _pump(tester, behind: () => behind++);

    showToast(context, 'New message', ToastType.info, () => opened++);
    await tester.pump(const Duration(milliseconds: 300));
    // It stays longer than a plain one.
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.tap(find.text('New message'));
    await tester.pump();

    expect(opened, 1);
    expect(behind, 0);
    expect(find.text('New message'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a plain toast lets touches through', (tester) async {
    var behind = 0;
    final context = await _pump(tester, behind: () => behind++);

    showToast(context, 'Saved');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(tester.getCenter(find.text('Saved')));

    expect(behind, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Saved'), findsNothing);
  });
}
