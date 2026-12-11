// The Android status bar icon of the mobile apps' push notifications: named in each manifest, one for
// every screen density, and white on transparent (Android draws only its shape).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  const sides = {'mdpi': 24, 'hdpi': 36, 'xhdpi': 48, 'xxhdpi': 72, 'xxxhdpi': 96};

  for (final app in ['student_mobile', 'landlord_mobile']) {
    final main = '../../apps/$app/android/app/src/main';

    test('$app points Firebase messaging at its notification icon', () {
      final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
      expect(
          manifest,
          matches(RegExp(r'android:name="com\.google\.firebase\.messaging\.default_notification_icon"\s+'
              r'android:resource="@drawable/ic_notification"')));
    });

    testWidgets('$app has a white shape on transparent for every density', (tester) async {
      for (final MapEntry(key: density, value: side) in sides.entries) {
        final file = File('$main/res/drawable-$density/ic_notification.png');
        expect(file.existsSync(), isTrue, reason: file.path);
        await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
          final image = (await codec.getNextFrame()).image;
          expect([image.width, image.height], [side, side], reason: file.path);
          final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
          var clear = 0, solid = 0, coloured = 0;
          for (var at = 0; at < pixels.lengthInBytes; at += 4) {
            final alpha = pixels.getUint8(at + 3);
            if (alpha == 0) clear++;
            if (alpha == 255) solid++;
            // Colour of a nearly clear pixel is rounded away by the decoder.
            if (alpha > 32 && [0, 1, 2].any((i) => pixels.getUint8(at + i) < 250)) coloured++;
          }
          expect(coloured, 0, reason: file.path);
          expect(clear, greaterThan(side * side ~/ 4), reason: file.path);
          expect(solid, greaterThan(side * side ~/ 10), reason: file.path);
          image.dispose();
        });
      }
    });
  }
}
