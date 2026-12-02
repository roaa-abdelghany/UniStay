// The mark is drawn from separate parts so that the launch animation can build it. Finished, it must be
// pixel for pixel the logo as it was drawn before it had parts.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// The logo's painter as it was before the launch animation, kept as the reference.
class _OriginalPainter extends CustomPainter {
  _OriginalPainter({required this.inverted});
  final bool inverted;

  @override
  void paint(Canvas canvas, Size size) {
    const vw = 200.0, vh = 215.0;
    final scale = (size.width / vw) < (size.height / vh) ? size.width / vw : size.height / vh;
    canvas.save();
    canvas.translate((size.width - vw * scale) / 2, (size.height - vh * scale) / 2);
    canvas.scale(scale);

    final dark = inverted ? const Color(0xFFE0F2FE) : AppColors.logoDark;
    final light = inverted ? Colors.white : AppColors.logoLight;
    final cut = inverted ? AppColors.primary : Colors.white;
    Paint fill(Color c) => Paint()..color = c..isAntiAlias = true;

    canvas.drawPath(
      Path()
        ..moveTo(100, 18)
        ..lineTo(18, 56)
        ..lineTo(50, 71)
        ..lineTo(50, 96)
        ..cubicTo(50, 135, 72, 169, 100, 198)
        ..close(),
      fill(dark),
    );
    canvas.drawPath(
      Path()
        ..moveTo(100, 18)
        ..lineTo(182, 56)
        ..lineTo(150, 71)
        ..lineTo(150, 96)
        ..cubicTo(150, 135, 128, 169, 100, 198)
        ..close(),
      fill(light),
    );
    canvas.drawLine(
      const Offset(161, 65),
      const Offset(161, 102),
      Paint()
        ..color = light
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(161, 107), 6, fill(light));
    canvas.drawPath(
      Path()
        ..moveTo(156, 112)
        ..lineTo(166, 112)
        ..lineTo(170, 132)
        ..lineTo(152, 132)
        ..close(),
      fill(light),
    );
    canvas.drawPath(
      Path()
        ..moveTo(52, 103)
        ..arcToPoint(const Offset(148, 103), radius: const Radius.circular(48), clockwise: true),
      Paint()
        ..color = cut
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      Path()
        ..moveTo(100, 72)
        ..lineTo(139, 104)
        ..cubicTo(141, 106, 139.5, 110, 136, 110)
        ..lineTo(130, 110)
        ..lineTo(130, 140)
        ..cubicTo(130, 143, 128, 145, 125, 145)
        ..lineTo(109, 145)
        ..lineTo(109, 124)
        ..lineTo(91, 124)
        ..lineTo(91, 145)
        ..lineTo(75, 145)
        ..cubicTo(72, 145, 70, 143, 70, 140)
        ..lineTo(70, 110)
        ..lineTo(64, 110)
        ..cubicTo(60.5, 110, 59, 106, 61, 104)
        ..close(),
      fill(cut),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(118, 78, 9, 16), const Radius.circular(1.5)),
      fill(cut),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OriginalPainter old) => old.inverted != inverted;
}

Future<Uint8List> _pixels(WidgetTester tester, CustomPainter painter, Size size) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await picture.toImage(size.width.ceil(), size.height.ceil());
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    return data.buffer.asUint8List();
  }))!;
}

/// How many bytes differ by more than [by].
int _changed(Uint8List a, Uint8List b, {int by = 12}) {
  var changed = 0;
  for (var i = 0; i < a.length; i++) {
    if ((a[i] - b[i]).abs() > by) changed++;
  }
  return changed;
}

const _sizes = [Size(36, 36), Size(64, 64), Size(112, 112), Size(300, 300), Size(200, 120)];

void main() {
  for (final inverted in [false, true]) {
    final palette = LogoPalette.of(inverted: inverted);
    final name = inverted ? 'inverted' : 'normal';

    testWidgets('the finished $name mark is exactly the logo', (tester) async {
      for (final size in _sizes) {
        final wanted = await _pixels(tester, _OriginalPainter(inverted: inverted), size);
        final got = await _pixels(tester, UniStayLogoPainter(palette: palette), size);
        expect(got, orderedEquals(wanted), reason: '$size');
        expect(wanted.any((byte) => byte != 0), isTrue);
      }
    });

    testWidgets('the $name build begins empty and ends on the logo without a jump', (tester) async {
      const size = Size.square(220);
      UniStayLogoPainter at(double ms) =>
          UniStayLogoPainter(palette: palette, progress: ms / LogoTimeline.total);
      final empty = await _pixels(tester, at(0), size);
      expect(empty.every((byte) => byte == 0), isTrue);

      final finished = await _pixels(tester, UniStayLogoPainter(palette: palette), size);
      final almost = await _pixels(tester, at(LogoTimeline.total - 0.01), size);
      expect(_changed(almost, finished), lessThan(60));

      // The cap's two drawings (board and pin in the air, whole halves once settled) meet without a jump:
      // only the smoothing of their edges differs, never by half a pixel's colour.
      final before = await _pixels(tester, at(LogoTimeline.capSettled - 0.01), size);
      final after = await _pixels(tester, at(LogoTimeline.capSettled), size);
      expect(_changed(before, after, by: 96), lessThan(20));
    });
  }

  testWidgets('every part moves: no two moments of the build look the same', (tester) async {
    const size = Size.square(150);
    Uint8List? last;
    for (final ms in [150, 350, 450, 700, 900, 1100, 1250, 1400, 1700, 2100]) {
      final now = await _pixels(
          tester, UniStayLogoPainter(palette: LogoPalette.normal, progress: ms / LogoTimeline.total), size);
      if (last != null) expect(_changed(last, now), greaterThan(100), reason: '$ms ms');
      last = now;
    }
  });

  testWidgets('a sway turns the tassel only', (tester) async {
    const size = Size.square(200);
    final still = await _pixels(tester, const UniStayLogoPainter(palette: LogoPalette.normal), size);
    final swayed =
        await _pixels(tester, const UniStayLogoPainter(palette: LogoPalette.normal, sway: -0.2), size);
    expect(_changed(still, swayed), greaterThan(40));
    // Nothing left of the tassel's side changes.
    final edge = (size.width * 0.74).floor();
    for (var y = 0; y < size.height; y++) {
      final from = y * size.width.toInt() * 4;
      expect(swayed.sublist(from, from + edge * 4), still.sublist(from, from + edge * 4));
    }
  });
}
