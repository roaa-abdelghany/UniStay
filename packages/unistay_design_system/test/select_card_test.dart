// The select cards, and the shared widgets that must not overflow on a narrow screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

Future<void> _pump(WidgetTester tester, Widget child,
    {double width = 360, ThemeData? theme, TextDirection direction = TextDirection.ltr}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme ?? AppTheme.light,
    builder: (_, app) => Directionality(textDirection: direction, child: app!),
    home: Scaffold(body: child),
  ));
}

BoxDecoration _frame(WidgetTester tester, String title) => tester
    .widget<AnimatedContainer>(find.ancestor(of: find.text(title), matching: find.byType(AnimatedContainer)))
    .decoration! as BoxDecoration;

void main() {
  for (final (name, theme, palette) in [
    ('light', AppTheme.light, UniPalette.light),
    ('dark', AppTheme.dark, UniPalette.dark),
  ]) {
    testWidgets('the selected card is outlined and tinted, and a tap chooses the other, $name', (tester) async {
      final semantics = tester.ensureSemantics();
      var chosen = 'First';
      await _pump(
        tester,
        theme: theme,
        StatefulBuilder(
          builder: (context, setState) => Row(
            children: [
              for (final title in ['First', 'Second'])
                Expanded(
                  child: SelectCard(
                    icon: Icons.bed_outlined,
                    title: title,
                    highlight: '2 waiting',
                    caption: '5 total',
                    selected: chosen == title,
                    onTap: () => setState(() => chosen = title),
                  ),
                ),
            ],
          ),
        ),
      );

      expect(_frame(tester, 'First').color, palette.primarySoft);
      expect((_frame(tester, 'First').border! as Border).top.color, palette.primaryText);
      expect(_frame(tester, 'Second').color, palette.surface);
      expect((_frame(tester, 'Second').border! as Border).top.color, palette.border);
      // Read as one selectable button with its counts.
      expect(
        tester.getSemantics(find.text('First')),
        matchesSemantics(
          label: 'First\n2 waiting\n5 total',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );

      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(_frame(tester, 'Second').color, palette.primarySoft);
      expect(_frame(tester, 'First').color, palette.surface);
      semantics.dispose();
    });
  }

  testWidgets('selecting animates, except with animations off', (tester) async {
    Duration duration() => tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).duration;
    final card = SelectCard(icon: Icons.bed_outlined, title: 'First', selected: true, onTap: () {});
    await _pump(tester, card);
    expect(duration(), const Duration(milliseconds: 180));

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    expect(duration(), Duration.zero);
  });

  for (final direction in TextDirection.values) {
    testWidgets('a button narrower than its label wraps it, ${direction.name}', (tester) async {
      await _pump(
        tester,
        direction: direction,
        Center(
          child: SizedBox(
            width: 90,
            child: SmallButton(
              label: 'Reschedule this visit',
              icon: Icons.add,
              expand: true,
              onPressed: () {},
              background: Colors.white,
              foreground: Colors.black,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(SmallButton)).width, 90);
    });
  }

  testWidgets('a small button keeps its natural width where there is room', (tester) async {
    await _pump(
      tester,
      Row(children: [
        SmallButton(label: 'Edit', onPressed: () {}, background: Colors.white, foreground: Colors.black),
      ]),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SmallButton)).width, lessThan(100));
  });

  testWidgets('segment labels stay whole inside their segment with very large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const labels = ['Needs answer', 'Upcoming', 'History'];
    await _pump(
      tester,
      SegmentedTabs<String>(
        value: labels.first,
        options: labels,
        labelOf: (l) => l,
        onChanged: (_) {},
        height: 34,
      ),
    );

    expect(tester.takeException(), isNull);
    for (final label in labels) {
      final text = tester.getRect(find.text(label));
      final segment = tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(AnimatedContainer)));
      expect(text.left, greaterThanOrEqualTo(segment.left), reason: label);
      expect(text.right, lessThanOrEqualTo(segment.right), reason: label);
      expect(text.height, lessThanOrEqualTo(segment.height), reason: label);
    }
  });

  testWidgets('a pill wraps in a narrow space', (tester) async {
    await _pump(
      tester,
      const Center(
        child: SizedBox(
          width: 80,
          child: Pill(label: 'Verified Student', icon: Icons.verified, background: Colors.white, foreground: Colors.black),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('a title header keeps a long title on one line at 360px, also with very large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, const SizedBox());
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        appBar: TitleHeader(
          title: 'Booking and Visit Requests of every kind',
          trailing: SmallButton(
            label: 'Add',
            onPressed: () {},
            background: AppColors.primary,
            foreground: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(find.textContaining('Booking')).maxLines, 1);
  });
}
