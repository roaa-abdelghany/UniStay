// Touch targets, motion that stops when asked to, counting totals and the map's price pin.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

Future<void> _pump(WidgetTester tester, Widget child, {bool still = false, double textScale = 1}) =>
    tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: still, textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      home: Scaffold(body: Center(child: child)),
    ));

void main() {
  testWidgets('small buttons take 48 px to touch, and a touch beside their drawing counts', (tester) async {
    var small = 0;
    var round = 0;
    var pill = 0;
    await _pump(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SmallButton(label: 'Go', onPressed: () => small++, background: Colors.blue, foreground: Colors.white),
          CircleIconBtn(icon: Icons.add, size: 24, tooltip: 'Add', onPressed: () => round++),
          ChoicePill(label: 'Pick', selected: false, onTap: () => pill++),
        ],
      ),
    );

    for (final finder in [find.byType(SmallButton), find.byType(CircleIconBtn), find.byType(ChoicePill)]) {
      final rect = tester.getRect(finder);
      expect(rect.height, greaterThanOrEqualTo(48));
      // Just inside the top edge, above what is drawn.
      await tester.tapAt(Offset(rect.center.dx, rect.top + 1));
    }
    expect((small, round, pill), (1, 1, 1));
  });

  group('a total', () {
    Widget total(int value) =>
        CountUpText(value: value, format: (v) => '$v items', style: const TextStyle(fontSize: 14));

    testWidgets('counts up to its value, and screen readers hear only that', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, total(400));

      expect(find.text('0 items'), findsOneWidget);
      expect(find.bySemanticsLabel('400 items'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('400 items'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('400 items'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('shows its value at once with reduced motion', (tester) async {
      await _pump(tester, total(400), still: true);
      await tester.pump();

      expect(find.text('400 items'), findsOneWidget);
    });
  });

  for (final still in [false, true]) {
    testWidgets(still ? 'a page is simply there with reduced motion' : 'a new page fades in', (tester) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const Text('Next'))),
            child: const Text('Open'),
          ),
        ),
        still: still,
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      final fades = tester
          .widgetList<FadeTransition>(find.ancestor(of: find.text('Next'), matching: find.byType(FadeTransition)))
          .map((f) => f.opacity.value);
      expect(fades.any((v) => v > 0 && v < 1), !still);
      await tester.pumpAndSettle();
    });
  }

  for (final textScale in [1.0, 2.0, 3.0]) {
    testWidgets('a price pin fits its marker at text x$textScale', (tester) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => SizedBox.fromSize(
            size: PriceTagPin.markerSize(context),
            child: const PriceTagPin(label: 'EGP 12.5K', active: true),
          ),
        ),
        textScale: textScale,
      );

      expect(tester.takeException(), isNull);
      final marker = tester.getRect(find.byType(PriceTagPin));
      expect(marker.height, greaterThanOrEqualTo(48));
      final label = tester.getRect(find.text('EGP 12.5K'));
      expect(marker.contains(label.topLeft) && marker.contains(label.bottomRight), isTrue);
    });
  }
}
