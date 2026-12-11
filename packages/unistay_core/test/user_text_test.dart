import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';

const _english = 'Quiet flat with air conditioning, and 24/7 building security.';
const _arabic = 'شقة هادئة قريبة من الجامعة، بها Wi-Fi.';

Future<Text> _pump(WidgetTester tester, TextDirection around, Widget child) async {
  await tester.pumpWidget(Directionality(textDirection: around, child: child));
  return tester.widget<Text>(find.byType(Text));
}

void main() {
  test('the direction comes from the words, and is unknown without any', () {
    expect(userTextDirection(_english), TextDirection.ltr);
    expect(userTextDirection(_arabic), TextDirection.rtl);
    expect(userTextDirection('24/7'), TextDirection.ltr);
    expect(userTextDirection(''), isNull);
    expect(userTextDirection('...'), isNull);
  });

  testWidgets('English in a right-to-left layout reads left to right and stays on the right', (tester) async {
    final text = await _pump(tester, TextDirection.rtl, const UserText(_english));

    expect(text.data, _english);
    expect(text.textDirection, TextDirection.ltr);
    expect(text.textAlign, TextAlign.right);
  });

  testWidgets('Arabic in a left-to-right layout reads right to left and stays on the left', (tester) async {
    final text = await _pump(tester, TextDirection.ltr, const UserText(_arabic));

    expect(text.textDirection, TextDirection.rtl);
    expect(text.textAlign, TextAlign.left);
  });

  testWidgets('the end is the layout\'s end, centred text stays centred', (tester) async {
    expect((await _pump(tester, TextDirection.rtl, const UserText(_english, textAlign: TextAlign.end))).textAlign,
        TextAlign.left);
    expect((await _pump(tester, TextDirection.rtl, const UserText(_english, textAlign: TextAlign.center))).textAlign,
        TextAlign.center);
  });

  testWidgets('text with no words takes the direction around it', (tester) async {
    expect((await _pump(tester, TextDirection.rtl, const UserText('...'))).textDirection, TextDirection.rtl);
  });

  test('inside a sentence only a line that reads the other way is isolated', () {
    expect(isolateUserText(_english, TextDirection.rtl), '\u2066$_english\u2069');
    expect(isolateUserText(_arabic, TextDirection.ltr), '\u2067$_arabic\u2069');
    expect(isolateUserText(_english, TextDirection.ltr), _english);
    expect(isolateUserText(_arabic, TextDirection.rtl), _arabic);
    expect(isolateUserText('', TextDirection.rtl), '');
    // An isolate ends with its line.
    expect(isolateUserText('$_english\n$_arabic', TextDirection.rtl), '\u2066$_english\u2069\n$_arabic');
  });

  test('a walking time is shown up to an hour, beyond that the distance alone', () {
    for (final code in ['en', 'ar']) {
      final l = lookupAppLocalizations(Locale(code));
      expect(distanceText(l, 0.4), '${l.commonDistanceKm(formatKm(0.4))} · ${l.walkAbout(7)}');
      expect(walkingTimeText(l, 25.4), isNull);
      expect(distanceText(l, 25.4), l.commonDistanceKm(formatKm(25.4)));
      expect(distanceText(l, 25.4, from: 'MSA University, October'),
          l.distanceFromCampus(formatKm(25.4), shortUniversityLabel(l, 'MSA University, October')));
    }
  });
}
