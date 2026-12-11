// Draws the app icons and Android notification icons of the three apps from the UniStay logo
// (`src/painters/logo.dart`) and writes them into the apps' platform folders. Run it from packages/unistay_design_system:
//
//   flutter test tool/generate_icons.dart
//
// It runs under the Flutter test runner because the logo is drawn by Flutter. The background colours below
// are repeated by hand, so change them together: `res/values/ic_launcher_colors.xml` (Android),
// `LaunchScreen.storyboard` (iOS), `web/manifest.json` and `web/index.html`, and `SplashBrand`
// (`src/splash/launch_splash.dart`).
//
// The launch screens are those colours alone, with no image: the app's animated start builds the mark.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/src/painters/logo.dart';
import 'package:unistay_design_system/src/tokens/colors.dart';

/// How one app's mark looks: students the blue logo on white, landlords the white logo on blue,
/// administrators the white logo on dark slate.
class _Brand {
  const _Brand(this.app, this.background, {this.inverted = false, this.mobile = true});

  final String app;
  final Color background;
  final bool inverted;

  /// Whether the app has Android and iOS folders. Every app has a web folder.
  final bool mobile;
}

const _brands = [
  _Brand('student_mobile', Colors.white),
  _Brand('landlord_mobile', AppColors.primary, inverted: true),
  _Brand('admin_web_dashboard', AppColors.slate900, inverted: true, mobile: false),
];

/// Android screen densities and their pixels per dp.
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

/// The side of an Android status bar icon, in dp.
const _notificationSide = 24;

/// Turns the inverted logo into a status bar icon, in straight RGBA: Android draws only the shape, so
/// every pixel becomes white, and what the logo cuts out in the brand colour becomes transparent.
void _silhouette(Uint8List pixels) {
  // The red channel runs from the cut's colour to that of the darker half.
  final cut = (AppColors.primary.r * 255).round();
  const body = 0xE0;
  for (var at = 0; at < pixels.length; at += 4) {
    final cover = ((pixels[at] - cut) / (body - cut)).clamp(0.0, 1.0);
    pixels[at + 3] = (pixels[at + 3] * cover).round();
    pixels.fillRange(at, at + 3, 255);
  }
}

void main() {
  testWidgets('writes the icons', (tester) async {
    expect(File('pubspec.yaml').readAsStringSync(), contains('name: unistay_design_system'),
        reason: 'run from packages/unistay_design_system');
    addTearDown(tester.view.reset);
    var count = 0;

    /// A square PNG of [side] pixels: the logo filling [mark] of it, on [background] (transparent when
    /// null) with corners rounded by [corner] of the side.
    Future<void> draw(String path, int side, _Brand brand,
        {required double mark, Color? background, double corner = 0, bool silhouette = false}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size.square(side.toDouble());
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: DecoratedBox(
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(side * corner)),
          child: Center(
            child: SizedBox.square(
              dimension: side * mark,
              child: FittedBox(
                child: UniStayLogo(size: LogoSize.lg, showText: false, inverted: brand.inverted),
              ),
            ),
          ),
        ),
      ));
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
        if (silhouette) _silhouette(pixels.buffer.asUint8List());
        // An iOS app icon must have no alpha channel, so a full square is written without one.
        final opaque = background != null && corner == 0;
        File(path)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(_png(pixels.buffer.asUint8List(), image.width, image.height, alpha: !opaque));
        image.dispose();
      });
      count++;
    }

    for (final brand in _brands) {
      final app = '../../apps/${brand.app}';
      final bg = brand.background;

      await draw('$app/web/favicon.png', 32, brand, mark: 0.92, background: bg, corner: 0.2);
      for (final side in [192, 512]) {
        // Full squares: also the home screen icon of iOS, which rounds it and shows no transparency.
        await draw('$app/web/icons/Icon-$side.png', side, brand, mark: 0.8, background: bg);
        // A maskable icon may be cut to a circle of 80% of its side.
        await draw('$app/web/icons/Icon-maskable-$side.png', side, brand, mark: 0.68, background: bg);
      }
      if (!brand.mobile) continue;

      final res = '$app/android/app/src/main/res';
      for (final MapEntry(key: density, value: scale) in _densities.entries) {
        await draw('$res/mipmap-$density/ic_launcher.png', (48 * scale).round(), brand,
            mark: 0.84, background: bg, corner: 0.18);
        // The adaptive icon (Android 8 and later): a 108 dp layer of which a 66 dp circle is always shown.
        await draw('$res/mipmap-$density/ic_launcher_foreground.png', (108 * scale).round(), brand, mark: 0.62);
        // The same shape for both apps, from the inverted logo whatever the app's own icon looks like.
        await draw('$res/drawable-$density/ic_notification.png', (_notificationSide * scale).round(),
            const _Brand('', Colors.white, inverted: true), mark: 1, silhouette: true);
      }

      final assets = '$app/ios/Runner/Assets.xcassets';
      final contents = jsonDecode(File('$assets/AppIcon.appiconset/Contents.json').readAsStringSync()) as Map;
      final sides = <String, int>{
        for (final image in (contents['images'] as List).cast<Map>())
          image['filename'] as String: (double.parse((image['size'] as String).split('x').first) *
                  int.parse((image['scale'] as String).replaceAll('x', '')))
              .round(),
      };
      for (final MapEntry(key: name, value: side) in sides.entries) {
        await draw('$assets/AppIcon.appiconset/$name', side, brand, mark: 0.8, background: bg);
      }
    }
    // ignore: avoid_print
    print('Wrote $count images.');
  });
}

/// Encodes straight RGBA [pixels] as a PNG, with or without its alpha channel.
Uint8List _png(Uint8List pixels, int width, int height, {required bool alpha}) {
  final channels = alpha ? 4 : 3;
  final rows = Uint8List((width * channels + 1) * height);
  var out = 0;
  for (var y = 0; y < height; y++) {
    rows[out++] = 0; // No filter.
    for (var x = 0; x < width; x++) {
      final at = (y * width + x) * 4;
      rows.setRange(out, out + channels, pixels, at);
      out += channels;
    }
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // Bits per channel.
    ..setUint8(9, alpha ? 6 : 2); // Truecolour, with or without alpha.
  final png = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    png
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(body)
      ..add((ByteData(4)..setUint32(0, _crc(body))).buffer.asUint8List());
  }

  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibCodec(level: 9).encode(rows));
  chunk('IEND', const []);
  return png.takeBytes();
}

int _crc(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
    }
  }
  return crc ^ 0xffffffff;
}
