import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../tokens/colors.dart';

enum LogoSize { sm, md, lg }

/// The official UniStay mark (graduation cap + map pin + house), drawn from
/// the prototype's SVG paths so it stays crisp at any size.
class UniStayLogo extends StatelessWidget {
  const UniStayLogo({super.key, this.size = LogoSize.md, this.showText = true, this.inverted = false});

  final LogoSize size;
  final bool showText;
  final bool inverted;

  /// The name written beside or beneath the mark.
  static const name = 'UniStay';

  /// The side of the mark and the font size of the name, at [size].
  static (double, double) metricsOf(LogoSize size) => switch (size) {
        LogoSize.lg => (112.0, 36.0),
        LogoSize.md => (64.0, 24.0),
        LogoSize.sm => (36.0, 18.0),
      };

  /// The gap between the mark and the name beneath it, at [LogoSize.lg].
  static const largeGap = 8.0;

  static TextStyle nameStyle(double fontSize, Color color) => TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1,
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    final (iconSize, fontSize) = metricsOf(size);
    final textColor = inverted ? Colors.white : (context.isDark ? Colors.white : AppColors.navy);

    final mark = SizedBox(
      width: iconSize,
      height: iconSize,
      child: CustomPaint(painter: UniStayLogoPainter(palette: LogoPalette.of(inverted: inverted))),
    );
    if (!showText) return mark;

    final text = Text(name, style: nameStyle(fontSize, textColor));

    if (size == LogoSize.sm) {
      return Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 8), text]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [mark, SizedBox(height: size == LogoSize.lg ? largeGap : 4), text],
    );
  }
}

/// The colours of the mark.
@immutable
class LogoPalette {
  const LogoPalette({required this.dark, required this.light, required this.cut, required this.spark});

  /// The left half of the cap and pin.
  final Color dark;

  /// The right half, and the tassel.
  final Color light;

  /// The arc, house and chimney.
  final Color cut;

  /// The passing lights of the build: never part of the finished mark.
  final Color spark;

  static const normal = LogoPalette(
    dark: AppColors.logoDark,
    light: AppColors.logoLight,
    cut: Colors.white,
    spark: Colors.white,
  );

  /// For a dark or brand-coloured background.
  static const inverted = LogoPalette(
    dark: Color(0xFFE0F2FE),
    light: Colors.white,
    cut: AppColors.primary,
    spark: Color(0xFF8CC4FF),
  );

  static LogoPalette of({required bool inverted}) => inverted ? LogoPalette.inverted : normal;

  static LogoPalette lerp(LogoPalette a, LogoPalette b, double t) => LogoPalette(
        dark: Color.lerp(a.dark, b.dark, t)!,
        light: Color.lerp(a.light, b.light, t)!,
        cut: Color.lerp(a.cut, b.cut, t)!,
        spark: Color.lerp(a.spark, b.spark, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is LogoPalette && other.dark == dark && other.light == light && other.cut == cut && other.spark == spark;

  @override
  int get hashCode => Object.hash(dark, light, cut, spark);
}

/// When each part of the mark moves while it is built, in milliseconds from the start. The name and the
/// tagline of the launch animation follow the same clock.
abstract final class LogoTimeline {
  static const total = 2100.0;

  /// The two halves of the pin swing in, meet, and spring apart a little.
  static const halvesStart = 40.0;
  static const halvesMeet = 440.0;
  static const halvesSettled = 680.0;

  static const arcStart = 470.0;
  static const arcEnd = 930.0;

  static const houseStart = 640.0;
  static const houseEnd = 1100.0;

  static const chimneyStart = 880.0;
  static const chimneyEnd = 1190.0;

  /// The window lights up, flickers once and goes out.
  static const windowStart = 1030.0;
  static const windowEnd = 2040.0;

  /// The cap's board falls, lands and bounces.
  static const capStart = 920.0;
  static const capLand = 1240.0;
  static const capSettled = 1500.0;

  static const shineStart = 1560.0;
  static const shineEnd = 2060.0;

  /// The letters of the name rise one after another.
  static const nameStart = 1300.0;
  static const nameStagger = 48.0;
  static const nameLetter = 400.0;

  static const taglineStart = 1640.0;
  static const taglineEnd = 2080.0;

  /// How far [t] is through the span from [from] to [to], from 0 to 1.
  static double span(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0).toDouble();
}

/// Draws the mark from its parts: the two halves of the cap and pin, the tassel, the arc, the house with
/// its window and chimney.
///
/// [progress] builds it, following [LogoTimeline]: at 0 there is nothing, and at 1 the finished mark.
/// [sway] turns the tassel about the point it hangs from, in radians.
class UniStayLogoPainter extends CustomPainter {
  const UniStayLogoPainter({required this.palette, this.progress = 1, this.sway = 0});

  final LogoPalette palette;
  final double progress;
  final double sway;

  /// The size of the drawing the paths below are given in.
  static const _view = Size(200, 215);

  /// The point the pin stands on, about which its halves swing and squash.
  static const _foot = Offset(100, 198);

  static const _tasselTop = Offset(161, 65);

  // Left half of cap + pin.
  static Path _leftHalf() => Path()
    ..moveTo(100, 18)
    ..lineTo(18, 56)
    ..lineTo(50, 71)
    ..lineTo(50, 96)
    ..cubicTo(50, 135, 72, 169, 100, 198)
    ..close();

  // Right half.
  static Path _rightHalf() => Path()
    ..moveTo(100, 18)
    ..lineTo(182, 56)
    ..lineTo(150, 71)
    ..lineTo(150, 96)
    ..cubicTo(150, 135, 128, 169, 100, 198)
    ..close();

  // While the cap is in the air a half is two parts, which together cover exactly the half above: the pin
  // with a rounded head, and the cap's board (a diamond whose side corners are the half's wing).

  static Path _leftPin() => Path()
    ..moveTo(100, 44)
    ..cubicTo(77, 44, 57, 55, 50, 71)
    ..lineTo(50, 96)
    ..cubicTo(50, 135, 72, 169, 100, 198)
    ..close();

  static Path _rightPin() => Path()
    ..moveTo(100, 44)
    ..cubicTo(123, 44, 143, 55, 150, 71)
    ..lineTo(150, 96)
    ..cubicTo(150, 135, 128, 169, 100, 198)
    ..close();

  static Path _pin() => Path()
    ..addPath(_leftPin(), Offset.zero)
    ..addPath(_rightPin(), Offset.zero);

  static Path _leftBoard() => Path()
    ..moveTo(100, 18)
    ..lineTo(18, 56)
    ..lineTo(50, 71)
    ..lineTo(100, 94)
    ..close();

  static Path _rightBoard() => Path()
    ..moveTo(100, 18)
    ..lineTo(182, 56)
    ..lineTo(150, 71)
    ..lineTo(100, 94)
    ..close();

  static Path _arc() => Path()
    ..moveTo(52, 103)
    ..arcToPoint(const Offset(148, 103), radius: const Radius.circular(48), clockwise: true);

  static Path _house() => Path()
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
    ..close();

  static const _chimney = Rect.fromLTWH(118, 78, 9, 16);

  /// The opening in the house, which lights up as a window.
  static const _window = Rect.fromLTRB(91, 124, 109, 145);

  static Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  static Color _faded(Color c, double opacity) => c.withValues(alpha: c.a * opacity.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    // SVG viewBox is 200 x 215; fit it into the square while keeping aspect.
    final scale = math.min(size.width / _view.width, size.height / _view.height);
    canvas.save();
    canvas.translate((size.width - _view.width * scale) / 2, (size.height - _view.height * scale) / 2);
    canvas.scale(scale);
    if (progress >= 1) {
      _paintFinished(canvas);
    } else {
      _paintBuilding(canvas, math.max(progress, 0) * LogoTimeline.total);
    }
    canvas.restore();
  }

  void _paintFinished(Canvas canvas) {
    canvas.drawPath(_leftHalf(), _fill(palette.dark));
    canvas.drawPath(_rightHalf(), _fill(palette.light));
    _paintTassel(canvas, sway, 1);
    _paintArc(canvas, _arc());
    canvas.drawPath(_house(), _fill(palette.cut));
    _paintChimney(canvas, _chimney, 1);
  }

  void _paintTassel(Canvas canvas, double angle, double opacity) {
    final color = _faded(palette.light, opacity);
    final turned = angle != 0;
    if (turned) {
      canvas.save();
      canvas.translate(_tasselTop.dx, _tasselTop.dy);
      canvas.rotate(angle);
      canvas.translate(-_tasselTop.dx, -_tasselTop.dy);
    }
    canvas.drawLine(
      _tasselTop,
      const Offset(161, 102),
      Paint()
        ..color = color
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(161, 107), 6, _fill(color));
    canvas.drawPath(
      Path()
        ..moveTo(156, 112)
        ..lineTo(166, 112)
        ..lineTo(170, 132)
        ..lineTo(152, 132)
        ..close(),
      _fill(color),
    );
    if (turned) canvas.restore();
  }

  void _paintArc(Canvas canvas, Path path) {
    canvas.drawPath(
      path,
      Paint()
        ..color = palette.cut
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintChimney(Canvas canvas, Rect rect, double opacity) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
      _fill(_faded(palette.cut, opacity)),
    );
  }

  /// The mark [t] milliseconds into its build.
  void _paintBuilding(Canvas canvas, double t) {
    if (t <= LogoTimeline.halvesStart) return;
    canvas.save();
    _squash(canvas, t);
    final capSettled = t >= LogoTimeline.capSettled;
    _paintHalf(canvas, t, side: -1, path: capSettled ? _leftHalf() : _leftPin(), color: palette.dark);
    _paintHalf(canvas, t, side: 1, path: capSettled ? _rightHalf() : _rightPin(), color: palette.light);
    _paintSeam(canvas, t);
    _paintCap(canvas, t);
    _paintBuildingArc(canvas, t);
    _paintBuildingHouse(canvas, t);
    _paintWindow(canvas, t);
    _paintShine(canvas, t);
    canvas.restore();
  }

  /// The whole mark gives under the landing cap, and springs back.
  void _squash(Canvas canvas, double t) {
    final since = t - LogoTimeline.capLand;
    if (since <= 0 || since >= 520) return;
    final amount = math.exp(-since / 120) * math.sin(2 * math.pi * since / 300) * (1 - since / 520);
    canvas.translate(_foot.dx, _foot.dy);
    canvas.scale(1 + 0.07 * amount, 1 - 0.11 * amount);
    canvas.translate(-_foot.dx, -_foot.dy);
  }

  /// One half of the pin, swinging in about its foot from [side] (-1 left, 1 right).
  void _paintHalf(Canvas canvas, double t, {required int side, required Path path, required Color color}) {
    var angle = 0.0;
    var shift = 0.0;
    if (t < LogoTimeline.halvesMeet) {
      final u = LogoTimeline.span(t, LogoTimeline.halvesStart, LogoTimeline.halvesMeet);
      final away = 1 - const Cubic(0.45, 0.05, 0.7, 0.6).transform(u);
      angle = 0.62 * away;
      shift = 34 * away;
    } else if (t < LogoTimeline.halvesSettled) {
      // They never cross: after meeting each springs back outwards and closes again.
      final v = LogoTimeline.span(t, LogoTimeline.halvesMeet, LogoTimeline.halvesSettled);
      angle = 0.1 * math.sin(math.pi * v) * (1 - v);
    }
    final opacity = LogoTimeline.span(t, LogoTimeline.halvesStart, LogoTimeline.halvesStart + 200);
    canvas.save();
    canvas.translate(_foot.dx + side * shift, _foot.dy);
    canvas.rotate(side * angle);
    canvas.translate(-_foot.dx, -_foot.dy);
    canvas.drawPath(path, _fill(_faded(color, opacity)));
    canvas.restore();
  }

  /// A flash along the join as the halves meet.
  void _paintSeam(Canvas canvas, double t) {
    final u = LogoTimeline.span(t, LogoTimeline.halvesMeet - 30, LogoTimeline.halvesMeet + 300);
    if (u <= 0 || u >= 1) return;
    final strength = math.sin(math.pi * math.pow(u, 0.55));
    final reach = Curves.easeOutCubic.transform(math.min(u * 1.8, 1));
    const middle = 121.0;
    for (final (width, blur, alpha) in [(9.0, 7.0, 0.8), (2.4, 1.2, 1.0)]) {
      canvas.drawLine(
        Offset(100, middle - 82 * reach),
        Offset(100, middle + 80 * reach),
        Paint()
          ..color = _faded(Color.lerp(palette.spark, Colors.white, 0.5)!, alpha * strength)
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
  }

  /// The cap's board falling onto the pin, and the tassel that trails and then swings from it.
  void _paintCap(Canvas canvas, double t) {
    if (t <= LogoTimeline.capStart) return;
    final fall = LogoTimeline.span(t, LogoTimeline.capStart, LogoTimeline.capLand);
    final bounce = LogoTimeline.span(t, LogoTimeline.capLand, LogoTimeline.capSettled);
    final falling = t < LogoTimeline.capLand;
    final lift = falling ? 84 * (1 - fall * fall) : 11 * math.sin(math.pi * bounce) * (1 - 0.35 * bounce);
    final tilt = falling ? -0.34 * (1 - Curves.easeInOut.transform(fall)) : 0.075 * math.sin(2 * math.pi * bounce) * (1 - bounce);
    final opacity = LogoTimeline.span(t, LogoTimeline.capStart, LogoTimeline.capStart + 130);
    final flying = t < LogoTimeline.capSettled;

    if (flying) {
      // The board's shadow on the pin sharpens as it comes down.
      final near = falling ? fall * fall : 1 - bounce;
      canvas.save();
      canvas.clipPath(_pin());
      canvas.translate(0, 9 + lift * 0.25);
      final shadow = Paint()
        ..color = Colors.black.withValues(alpha: 0.22 * near)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + lift * 0.12);
      canvas.drawPath(_leftBoard(), shadow);
      canvas.drawPath(_rightBoard(), shadow);
      canvas.restore();
    }

    canvas.save();
    canvas.translate(100, 56 - lift);
    canvas.rotate(tilt);
    canvas.translate(-100, -56);
    if (flying) {
      canvas.drawPath(_leftBoard(), _fill(_faded(palette.dark, opacity)));
      canvas.drawPath(_rightBoard(), _fill(_faded(palette.light, opacity)));
    }
    _paintTassel(canvas, _tasselSwing(t) + sway, opacity);
    canvas.restore();
  }

  /// The tassel streams out as the cap falls, then swings back and out again until it hangs still. A positive
  /// angle would turn it into the pin, which it never does: it stops against it and swings away.
  static double _tasselSwing(double t) {
    const trailing = -0.85;
    if (t < LogoTimeline.capLand) {
      final fall = LogoTimeline.span(t, LogoTimeline.capStart, LogoTimeline.capLand);
      return trailing - 0.25 * math.sin(math.pi * fall);
    }
    final since = t - LogoTimeline.capLand;
    // Held to nothing at the end, so that the finished mark is exact.
    final rest = 1 - Curves.easeInOut.transform(LogoTimeline.span(t, LogoTimeline.total - 360, LogoTimeline.total));
    return trailing * math.exp(-since / 430) * (0.5 + 0.5 * math.cos(2 * math.pi * since / 500)) * rest;
  }

  /// The arc draws itself round from left to right, led by a point of light.
  void _paintBuildingArc(Canvas canvas, double t) {
    final u = LogoTimeline.span(t, LogoTimeline.arcStart, LogoTimeline.arcEnd);
    if (u <= 0) return;
    if (u >= 1) return _paintArc(canvas, _arc());
    final metric = _arc().computeMetrics().first;
    final length = metric.length * Curves.easeInOutCubic.transform(u);
    _paintArc(canvas, metric.extractPath(0, length));
    final tip = metric.getTangentForOffset(length)?.position;
    if (tip == null) return;
    final glow = math.sin(math.pi * math.min(u * 1.1, 1));
    canvas.drawCircle(
      tip,
      9,
      Paint()
        ..color = _faded(palette.spark, 0.85 * glow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(tip, 3.6, _fill(_faded(Color.lerp(palette.cut, palette.spark, 0.35)!, glow)));
  }

  /// The house rises inside the pin and overshoots a little; the chimney then pops out of its roof.
  void _paintBuildingHouse(Canvas canvas, double t) {
    final u = LogoTimeline.span(t, LogoTimeline.houseStart, LogoTimeline.houseEnd);
    if (u <= 0) return;
    final risen = const Cubic(0.2, 0.9, 0.25, 1.28).transform(u);
    final opacity = LogoTimeline.span(u, 0, 0.3);
    canvas.save();
    // It comes up from inside the pin, never from outside it.
    if (u < 0.6) canvas.clipPath(_pin());
    canvas.translate(100, 145 + 46 * (1 - risen));
    canvas.scale(lerpDouble(0.5, 1, risen)!);
    canvas.translate(-100, -145);
    final c = LogoTimeline.span(t, LogoTimeline.chimneyStart, LogoTimeline.chimneyEnd);
    if (c > 0) {
      final up = 17 * (1 - const Cubic(0.3, 1, 0.35, 1.45).transform(c));
      // The foot of the chimney stays in the roof while its top overshoots.
      _paintChimney(
        canvas,
        Rect.fromLTRB(_chimney.left, _chimney.top + up, _chimney.right, _chimney.bottom + math.max(up, 0)),
        1,
      );
    }
    canvas.drawPath(_house(), _fill(_faded(palette.cut, opacity)));
    canvas.restore();
  }

  /// How bright the window is, [t] milliseconds in: it catches, dips, shines and goes out.
  static double _windowLight(double t) {
    const keys = [
      (LogoTimeline.windowStart, 0.0),
      (1100.0, 0.9),
      (1150.0, 0.5),
      (1230.0, 1.0),
      (1800.0, 1.0),
      (LogoTimeline.windowEnd, 0.0),
    ];
    for (var i = 1; i < keys.length; i++) {
      final (from, a) = keys[i - 1];
      final (to, b) = keys[i];
      if (t >= from && t < to) return lerpDouble(a, b, Curves.easeInOut.transform(LogoTimeline.span(t, from, to)))!;
    }
    return 0;
  }

  void _paintWindow(Canvas canvas, double t) {
    final light = _windowLight(t);
    if (light <= 0) return;
    const warm = Color(0xFFFFC53D);
    // Dim light is pale rather than see-through, which over the blue of the pin would turn it grey.
    Color lit(Color full) => Color.lerp(Colors.white, full, math.min(light * 1.15, 1))!;
    final opacity = math.min(light * 1.8, 1.0);
    // The warmth it throws on white walls around it. Over a blue house it would only look grey.
    if (palette.cut.computeLuminance() > 0.5) {
      final spill = Rect.fromCircle(center: _window.center, radius: 40);
      canvas.save();
      canvas.clipPath(_house());
      canvas.drawCircle(
        spill.center,
        spill.width / 2,
        Paint()
          ..shader = RadialGradient(
            colors: [warm.withValues(alpha: 0.55 * light), warm.withValues(alpha: 0.2 * light), warm.withValues(alpha: 0)],
            stops: const [0, 0.5, 1],
          ).createShader(spill),
      );
      canvas.restore();
    }
    canvas.drawRect(
      _window,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [lit(const Color(0xFFFFE27A)), lit(warm), lit(const Color(0xFFFF9F1C))],
        ).createShader(_window)
        ..color = Colors.white.withValues(alpha: opacity),
    );
    // Its panes.
    final pane = Paint()
      ..color = _faded(palette.cut, opacity)
      ..strokeWidth = 1.8;
    canvas.drawLine(Offset(_window.center.dx, _window.top), Offset(_window.center.dx, _window.bottom), pane);
    canvas.drawLine(Offset(_window.left, _window.center.dy), Offset(_window.right, _window.center.dy), pane);
  }

  /// One sweep of light across the finished cap and pin.
  void _paintShine(Canvas canvas, double t) {
    final u = LogoTimeline.span(t, LogoTimeline.shineStart, LogoTimeline.shineEnd);
    if (u <= 0 || u >= 1) return;
    final centre = lerpDouble(-40, 250, Curves.easeInOut.transform(u))!;
    final glint = palette.spark;
    canvas.save();
    canvas.clipPath(Path()
      ..addPath(_leftHalf(), Offset.zero)
      ..addPath(_rightHalf(), Offset.zero));
    // A slanted band, clear at both of its edges.
    canvas.drawRect(
      Offset.zero & _view,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(centre - 26, 92),
          Offset(centre + 26, 124),
          [glint.withValues(alpha: 0), glint.withValues(alpha: 0.72), glint.withValues(alpha: 0)],
          [0, 0.5, 1],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant UniStayLogoPainter old) =>
      old.palette != palette || old.progress != progress || old.sway != sway;
}
