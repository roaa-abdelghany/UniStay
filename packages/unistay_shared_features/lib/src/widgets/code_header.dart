import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// The picture above the email code screen, drawn in code.
///
/// An envelope arrives and, once the email is on its way, opens: a letter rises out of it with six
/// dots, which fill as the boxes do. It floats while it waits, flies off and back in for a new code,
/// wobbles at a wrong one and turns into a check mark on success. With reduced motion it is drawn
/// still, in whatever state it is in.
class CodeHeader extends StatefulWidget {
  const CodeHeader({
    super.key,
    required this.height,
    required this.open,
    this.filled = 0,
    this.wrong = false,
    this.shakes = 0,
    this.flights = 0,
    this.link = false,
    this.done = false,
  });

  final double height;

  /// Whether the letter is out of the envelope.
  final bool open;

  /// How many of the six dots are filled.
  final int filled;

  /// Whether the filled dots show a refused code.
  final bool wrong;

  /// Raising it makes the envelope wobble once.
  final int shakes;

  /// Raising it sends the envelope off and brings the new one in.
  final int flights;

  /// The letter carries a link instead of the dots.
  final bool link;

  /// The envelope becomes a check mark.
  final bool done;

  static const introDuration = Duration(milliseconds: 450);
  static const openDuration = Duration(milliseconds: 550);
  static const floatPeriod = Duration(milliseconds: 2600);
  static const flightDuration = Duration(milliseconds: 900);
  static const wobbleDuration = Duration(milliseconds: 500);
  static const successDuration = Duration(milliseconds: 700);

  @override
  State<CodeHeader> createState() => _CodeHeaderState();
}

class _CodeHeaderState extends State<CodeHeader> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: CodeHeader.introDuration);
  late final AnimationController _open = AnimationController(vsync: this, duration: CodeHeader.openDuration);
  late final AnimationController _float = AnimationController(vsync: this, duration: CodeHeader.floatPeriod);
  late final AnimationController _flight =
      AnimationController(vsync: this, duration: CodeHeader.flightDuration, value: 1);
  late final AnimationController _wobble =
      AnimationController(vsync: this, duration: CodeHeader.wobbleDuration, value: 1);
  late final AnimationController _success =
      AnimationController(vsync: this, duration: CodeHeader.successDuration);
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = reduceMotionOf(context);
    _follow();
  }

  @override
  void didUpdateWidget(covariant CodeHeader old) {
    super.didUpdateWidget(old);
    if (!_still) {
      if (widget.shakes > old.shakes) _wobble.forward(from: 0);
      if (widget.flights > old.flights) _flight.forward(from: 0);
    }
    _follow();
  }

  /// Takes every animation towards what the widget now says, or puts it there at once.
  void _follow() {
    if (_still) {
      _intro.value = 1;
      _open.value = widget.open ? 1 : 0;
      _flight.value = 1;
      _wobble.value = 1;
      _success.value = widget.done ? 1 : 0;
      _float
        ..stop()
        ..value = 0;
      return;
    }
    if (_intro.status == AnimationStatus.dismissed) _intro.forward();
    if (widget.open) {
      if (_open.value < 1 && _open.status != AnimationStatus.forward) _open.forward();
    } else if (_open.value > 0 && _open.status != AnimationStatus.reverse) {
      _open.reverse();
    }
    if (widget.done) {
      _float.stop();
      if (_success.status == AnimationStatus.dismissed) _success.forward();
    } else {
      _success.value = 0;
      if (!_float.isAnimating) _float.repeat();
    }
  }

  @override
  void dispose() {
    for (final c in [_intro, _open, _float, _flight, _wobble, _success]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.isDark;
    final size = Size(widget.height * EnvelopePainter.design.aspectRatio, widget.height);
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: motionDuration(context, const Duration(milliseconds: 250)),
        curve: Curves.easeOutCubic,
        height: widget.height,
        width: double.infinity,
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.fromSize(
            size: size,
            // Its own layer: it moves all the time, and nothing else has to be painted again.
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: widget.filled.toDouble()),
                    duration: motionDuration(context, const Duration(milliseconds: 300)),
                    curve: Curves.easeOut,
                    builder: (_, filled, __) => CustomPaint(
                      key: const Key('code-header'),
                      painter: EnvelopePainter(
                        intro: _intro,
                        open: _open,
                        float: _float,
                        flight: _flight,
                        wobble: _wobble,
                        success: _success,
                        filled: filled,
                        wrong: widget.wrong,
                        link: widget.link,
                        halo: p.primarySoft,
                        paper: dark ? AppColors.slate100 : Colors.white,
                        dark: dark,
                      ),
                    ),
                  ),
                  if (widget.done)
                    AnimatedBuilder(
                      animation: _success,
                      builder: (_, __) {
                        final t = const Interval(0.3, 1).transform(_success.value);
                        return Center(
                          child: Transform.scale(
                            // Lands with a small bounce.
                            scale: 0.4 + 0.6 * Curves.easeOutBack.transform(t),
                            child: Opacity(
                              opacity: (t * 3).clamp(0.0, 1.0),
                              child: CustomPaint(
                                key: const Key('code-check'),
                                size: Size.square(widget.height * 0.72),
                                painter: CheckMarkPainter(
                                  progress: Curves.easeInOut.transform(t),
                                  color: dark ? AppColors.emerald300 : AppColors.emerald600,
                                  fill: dark ? AppColors.emerald900 : AppColors.emerald100,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the envelope, its letter and what flies around them, in a [design]-sized space.
@visibleForTesting
class EnvelopePainter extends CustomPainter {
  EnvelopePainter({
    required this.intro,
    required this.open,
    required this.float,
    required this.flight,
    required this.wobble,
    required this.success,
    required this.filled,
    required this.wrong,
    required this.link,
    required this.halo,
    required this.paper,
    required this.dark,
  }) : super(repaint: Listenable.merge([intro, open, float, flight, wobble, success]));

  static const design = Size(240, 180);

  final Animation<double> intro;
  final Animation<double> open;
  final Animation<double> float;
  final Animation<double> flight;
  final Animation<double> wobble;
  final Animation<double> success;

  /// How many dots are filled; between whole numbers while one is filling.
  final double filled;
  final bool wrong;
  final bool link;
  final Color halo;
  final Color paper;
  final bool dark;

  /// How far the envelope is off its resting height.
  double get lift => math.sin(float.value * 2 * math.pi) * 5;

  /// The envelope's tilt while it wobbles.
  double get tilt {
    final t = wobble.value;
    return t >= 1 ? 0 : math.sin(t * math.pi * 6) * 0.16 * (1 - t);
  }

  /// Where the flight to and from the screen has the envelope: its offset, turn, how visible it
  /// is, and how far it may be open.
  ({Offset offset, double turn, double opacity, double open}) get pose {
    final t = flight.value;
    if (t >= 1) return (offset: Offset.zero, turn: 0, opacity: 1, open: 1);
    if (t < 0.35) {
      // Closes and leaves to the upper right.
      final u = t / 0.35;
      final e = Curves.easeInCubic.transform(u);
      return (offset: Offset(210 * e, -60 * e), turn: 0.35 * e, opacity: 1 - e, open: math.max(0, 1 - u * 2));
    }
    if (t < 0.72) {
      // The new one swoops in from the left.
      final u = (t - 0.35) / 0.37;
      final e = Curves.easeOutCubic.transform(u);
      return (
        offset: Offset(-210 * (1 - e), 34 * math.sin(u * math.pi) - 30 * (1 - e)),
        turn: -0.35 * (1 - e),
        opacity: e,
        open: 0,
      );
    }
    return (offset: Offset.zero, turn: 0, opacity: 1, open: (t - 0.72) / 0.28);
  }

  /// How far the envelope is open, from shut (0) to the letter out (1).
  double get openness => math.min(open.value, pose.open);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / design.width, size.height / design.height);
    canvas
      ..save()
      ..translate((size.width - design.width * scale) / 2, (size.height - design.height * scale) / 2)
      ..scale(scale);
    final arrived = Curves.easeOutBack.transform(intro.value);
    final gone = const Interval(0, 0.45, curve: Curves.easeInCubic).transform(success.value);

    _paintHalo(canvas, arrived);
    if (gone < 1) {
      final flying = pose;
      final rise = lift;
      // The shadow stays on the ground and shrinks as the envelope lifts.
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(120 + flying.offset.dx * 0.6, 170),
          width: (96 + rise * 2.4) * arrived * (1 - gone),
          height: 9,
        ),
        Paint()..color = Colors.black.withValues(alpha: (dark ? 0.35 : 0.10) * flying.opacity * (1 - gone)),
      );
      if (flight.value < 1) _paintTrail(canvas, flying.offset);

      final visible = (flying.opacity * (1 - gone)).clamp(0.0, 1.0);
      canvas.save();
      canvas
        ..translate(120 + flying.offset.dx, 124 + flying.offset.dy + rise)
        ..rotate(tilt + flying.turn)
        ..scale(arrived * (1 - 0.6 * gone))
        ..translate(-120, -124);
      if (visible < 1) {
        canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: visible));
      }
      _paintEnvelope(canvas, openness * (1 - gone));
      if (visible < 1) canvas.restore();
      canvas.restore();
    }
    _paintBurst(canvas);
    canvas.restore();
  }

  void _paintHalo(Canvas canvas, double arrived) {
    final breathe = math.sin(float.value * 2 * math.pi);
    final done = success.value;
    final colour = Color.lerp(halo, dark ? AppColors.emerald900 : AppColors.emerald100, done)!;
    canvas
      ..drawCircle(const Offset(120, 92), (80 + 3 * breathe) * arrived, Paint()..color = colour.withValues(alpha: 0.55))
      ..drawCircle(const Offset(120, 92), (62 - 2 * breathe) * arrived, Paint()..color = colour);
    // Sparks around it, each twinkling at its own moment.
    const sparks = [(Offset(34, 52), 3.5, 0.0), (Offset(206, 40), 4.5, 0.3), (Offset(214, 124), 3.0, 0.6), (Offset(24, 122), 2.5, 0.85)];
    for (final (at, radius, phase) in sparks) {
      final shine = 0.5 + 0.5 * math.sin((float.value + phase) * 2 * math.pi);
      _paintSpark(canvas, at, radius * (0.7 + 0.6 * shine) * arrived,
          AppColors.brightBlue.withValues(alpha: (0.25 + 0.55 * shine) * (1 - done)));
    }
  }

  void _paintSpark(Canvas canvas, Offset at, double r, Color colour) {
    final path = Path()
      ..moveTo(at.dx, at.dy - r * 1.6)
      ..quadraticBezierTo(at.dx, at.dy, at.dx + r * 1.6, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r * 1.6)
      ..quadraticBezierTo(at.dx, at.dy, at.dx - r * 1.6, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r * 1.6);
    canvas.drawPath(path, Paint()..color = colour);
  }

  void _paintTrail(Canvas canvas, Offset offset) {
    final strength = (offset.distance / 120).clamp(0.0, 1.0);
    if (strength == 0) return;
    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = AppColors.brightBlue.withValues(alpha: 0.5 * strength);
    for (final (dy, length) in const [(-20.0, 34.0), (0.0, 52.0), (20.0, 26.0)]) {
      final start = Offset(120 + offset.dx - 74, 124 + offset.dy + dy);
      canvas.drawLine(start, start - Offset(length * strength, 0), line);
    }
  }

  void _paintEnvelope(Canvas canvas, double openness) {
    // A wrong code flushes the envelope for a moment.
    final alarm = wobble.value >= 1 ? 0.0 : math.sin(wobble.value * math.pi);
    Color tint(Color colour) => Color.lerp(colour, AppColors.rose500, alarm)!;
    const left = 54.0, right = 186.0, top = 82.0, bottom = 166.0;
    const body = Rect.fromLTRB(left, top, right, bottom);
    const corner = Radius.circular(14);

    // First the flap opens, then the letter rises.
    final flap = const Interval(0, 0.55, curve: Curves.easeInOut).transform(openness);
    final rise = const Interval(0.4, 1, curve: Curves.easeOutBack).transform(openness);
    final tip = lerpDouble(top + 52, top - 62, flap)!;
    final flapPath = Path()
      ..moveTo(left + 4, top + 2)
      ..lineTo(120 - 9, lerpDouble(top + 2, tip, 0.9)!)
      ..quadraticBezierTo(120, tip, 120 + 9, lerpDouble(top + 2, tip, 0.9)!)
      ..lineTo(right - 4, top + 2)
      ..close();

    canvas.drawRRect(RRect.fromRectAndRadius(body, corner), Paint()..color = tint(AppColors.logoDark));
    final raised = tip < top;
    if (raised) canvas.drawPath(flapPath, Paint()..color = tint(AppColors.logoLight));

    _paintLetter(canvas, Rect.fromLTWH(70, top + 8 - 52 * rise, 100, 72));

    // The pocket in front of the letter.
    final pocket = Path()
      ..moveTo(left, top + 4)
      ..lineTo(120, top + 50)
      ..lineTo(right, top + 4)
      ..lineTo(right, bottom - corner.y)
      ..arcToPoint(const Offset(right - 14, bottom), radius: corner)
      ..lineTo(left + 14, bottom)
      ..arcToPoint(const Offset(left, bottom - 14), radius: corner)
      ..close();
    canvas.drawPath(
      pocket,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint(AppColors.brightBlue), tint(AppColors.primaryHover)],
        ).createShader(body),
    );
    final fold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.28);
    canvas
      ..drawLine(const Offset(left + 8, bottom - 6), const Offset(108, top + 46), fold)
      ..drawLine(const Offset(right - 8, bottom - 6), const Offset(132, top + 46), fold);

    if (!raised) {
      canvas
        ..drawPath(flapPath, Paint()..color = tint(AppColors.brightBlue))
        ..drawPath(flapPath, fold);
    }
  }

  void _paintLetter(Canvas canvas, Rect sheet) {
    final shape = RRect.fromRectAndRadius(sheet, const Radius.circular(10));
    canvas
      ..drawRRect(shape.shift(const Offset(0, 3)), Paint()..color = Colors.black.withValues(alpha: 0.12))
      ..drawRRect(shape, Paint()..color = paper);
    final ink = Paint()..color = AppColors.slate200;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(sheet.left + 30, sheet.top + 12, 48, 5), const Radius.circular(3)),
      ink,
    );
    final middle = sheet.top + 34;
    if (link) {
      final chain = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..color = AppColors.primary;
      canvas
        ..save()
        ..translate(120, middle)
        ..rotate(-math.pi / 9);
      for (final x in const [-9.0, 9.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 0), width: 28, height: 15), const Radius.circular(8)),
          chain,
        );
      }
      canvas.restore();
      return;
    }
    for (var i = 0; i < 6; i++) {
      final at = Offset(120 - 37.5 + i * 15, middle);
      final part = (filled - i).clamp(0.0, 1.0);
      canvas.drawCircle(at, 4.5, Paint()..color = AppColors.slate300);
      if (part > 0) {
        // Swells as it fills, then settles.
        canvas.drawCircle(
          at,
          4.5 * part + 2.5 * math.sin(part * math.pi),
          Paint()..color = wrong ? AppColors.rose600 : AppColors.primary,
        );
      }
    }
  }

  /// Confetti thrown out as the check mark lands.
  void _paintBurst(Canvas canvas) {
    final t = const Interval(0.4, 1, curve: Curves.easeOutCubic).transform(success.value);
    if (t <= 0 || t >= 1) return;
    const colours = [AppColors.emerald600, AppColors.brightBlue, AppColors.amber400];
    for (var i = 0; i < 14; i++) {
      final angle = i * 2 * math.pi / 14 + (i.isEven ? 0.12 : -0.08);
      final distance = 48 + (i % 3 == 0 ? 70 : 52) * t;
      final at = const Offset(120, 90) + Offset(math.cos(angle), math.sin(angle)) * distance;
      canvas.drawCircle(at, (i.isEven ? 4.5 : 3) * (1 - t) + 0.5,
          Paint()..color = colours[i % colours.length].withValues(alpha: 1 - t));
    }
  }

  @override
  bool shouldRepaint(EnvelopePainter old) =>
      old.filled != filled || old.wrong != wrong || old.link != link || old.paper != paper || old.halo != halo;
}

/// Draws the circle first, then the mark inside it, as [progress] goes from 0 to 1.
@visibleForTesting
class CheckMarkPainter extends CustomPainter {
  CheckMarkPainter({required this.progress, required this.color, required this.fill});

  final double progress;
  final Color color;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 4;
    final ring = (progress / 0.55).clamp(0.0, 1.0);
    final mark = ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
    canvas.drawCircle(centre, radius * ring, Paint()..color = fill);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide / 16
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawArc(
        Rect.fromCircle(center: centre, radius: radius), -math.pi / 2, 2 * math.pi * ring, false, stroke);
    if (mark == 0) return;
    final path = Path()
      ..moveTo(size.width * 0.30, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.71, size.height * 0.37);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * mark), stroke);
  }

  @override
  bool shouldRepaint(CheckMarkPainter old) =>
      old.progress != progress || old.color != color || old.fill != fill;
}
