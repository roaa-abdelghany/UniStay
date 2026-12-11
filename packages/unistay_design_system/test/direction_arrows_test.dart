import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// Whether the chevron [icon] points left on screen: its glyph, mirrored or not.
bool _pointsLeft(WidgetTester tester, Finder icon) {
  final glyph = tester.widget<Icon>(icon).icon;
  expect(glyph, anyOf(Icons.chevron_left_rounded, Icons.chevron_right_rounded));
  // An icon that follows the text direction is wrapped in a horizontal flip.
  final mirrored = find.descendant(of: icon, matching: find.byType(Transform)).evaluate().isNotEmpty;
  return (glyph == Icons.chevron_left_rounded) != mirrored;
}

Future<void> _pump(WidgetTester tester, TextDirection direction, Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Directionality(textDirection: direction, child: Scaffold(body: child)),
      ),
    );

void main() {
  for (final direction in TextDirection.values) {
    final rtl = direction == TextDirection.rtl;

    testWidgets('the sub-screen back arrow points to the start (${direction.name})', (tester) async {
      await _pump(tester, direction, const SubHeader(title: 'Title'));

      final arrow = find.descendant(of: find.byType(CircleIconBtn), matching: find.byType(Icon));
      expect(_pointsLeft(tester, arrow), !rtl);
    });

    testWidgets('the profile row chevron points to the end (${direction.name})', (tester) async {
      await _pump(tester, direction, ProfileRow(icon: Icons.help_outline, label: 'Help', onTap: () {}));

      // The row's last icon is the chevron.
      expect(_pointsLeft(tester, find.byType(Icon).last), rtl);
    });
  }
}
