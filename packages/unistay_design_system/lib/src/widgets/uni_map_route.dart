import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../tokens/colors.dart';

/// A line a [UniMap] draws from one place to another, such as from a university to a room.
///
/// With a [path] it follows that way, drawn solid; without one it is the straight line between the
/// two, drawn dashed. The map draws it from [from] outwards when it first appears and whenever the
/// line changes.
class UniMapRoute {
  const UniMapRoute(
      {required this.from, required this.to, required this.fromLabel, this.badge, this.path = const []});

  /// The points of the way between [from] and [to], in order; empty for a direct line.
  final List<({double lat, double lng})> path;

  /// Latitude and longitude in degrees.
  final ({double lat, double lng}) from;
  final ({double lat, double lng}) to;

  /// The name written beside the start.
  final String fromLabel;

  /// What is written halfway along the line when [progress] (0 to 1) of it is drawn, so that the
  /// numbers in it can count up with the line.
  final String Function(double progress)? badge;

  /// How long the line takes to draw, and how: anything that counts along with it uses both.
  static const Duration drawDuration = Duration(milliseconds: 750);
  static const Curve drawCurve = Curves.easeInOutCubic;

  /// Whether [other] is the same line, which is then not drawn again.
  bool sameLine(UniMapRoute? other) =>
      other != null && other.from == from && other.to == to && listEquals(other.path, path);
}

Offset _screen(MapCamera camera, ({double lat, double lng}) at) =>
    camera.latLngToScreenOffset(LatLng(at.lat, at.lng));

/// The two ends on the screen.
({Offset from, Offset to}) _onScreen(MapCamera camera, UniMapRoute route) =>
    (from: _screen(camera, route.from), to: _screen(camera, route.to));

/// The points between them on the screen.
List<Offset> _between(MapCamera camera, UniMapRoute route) =>
    [for (final point in route.path) _screen(camera, point)];

/// How long the way through [points] is.
double _length(List<Offset> points) {
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += (points[i] - points[i - 1]).distance;
  }
  return length;
}

/// The way through [points] up to [share] (0 to 1) of its length; its last point is the head.
List<Offset> _upTo(List<Offset> points, double share) {
  if (share >= 1) return points;
  var left = _length(points) * math.max(0, share);
  final taken = [points.first];
  for (var i = 1; i < points.length; i++) {
    final step = (points[i] - points[i - 1]).distance;
    if (step >= left) {
      taken.add(step == 0 ? points[i] : Offset.lerp(points[i - 1], points[i], left / step)!);
      break;
    }
    left -= step;
    taken.add(points[i]);
  }
  return taken;
}

/// The line itself, drawn under the map's pins. [leaving] is the line before, on its way out.
class UniRouteLineLayer extends StatelessWidget {
  const UniRouteLineLayer({
    super.key,
    required this.route,
    required this.leaving,
    required this.draw,
    required this.pulse,
    required this.leave,
  });

  final UniMapRoute? route;
  final UniMapRoute? leaving;
  final Animation<double> draw;
  final Animation<double> pulse;
  final Animation<double> leave;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final current = route;
    final old = leaving;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([draw, pulse, leave]),
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            if (old != null)
              CustomPaint(
                painter: UniRoutePainter(
                  ends: _onScreen(camera, old),
                  via: _between(camera, old),
                  progress: 1,
                  pulse: 0,
                  opacity: 1 - leave.value,
                ),
              ),
            if (current != null)
              CustomPaint(
                key: const Key('uni-route-line'),
                painter: UniRoutePainter(
                  ends: _onScreen(camera, current),
                  via: _between(camera, current),
                  progress: UniMapRoute.drawCurve.transform(draw.value),
                  pulse: pulse.value,
                  opacity: 1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Paints [progress] of the line from `ends.from` to `ends.to`, with a dot at its head and, at the
/// end, rings that spread out while [pulse] runs from 0 to 1.
class UniRoutePainter extends CustomPainter {
  const UniRoutePainter(
      {required this.ends, required this.progress, required this.pulse, required this.opacity, this.via = const []});

  final ({Offset from, Offset to}) ends;

  /// The points of the way between the ends; empty for a direct line.
  final List<Offset> via;
  final double progress;
  final double pulse;
  final double opacity;

  static const double _dash = 10;
  static const double _gap = 7;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final start = ends.from;
    final end = ends.to;
    final drawn = via.isEmpty ? [start, Offset.lerp(start, end, progress)!] : _upTo([start, ...via, end], progress);
    final head = drawn.last;

    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color.withValues(alpha: color.a * opacity);

    // The rings lie under the line.
    if (progress >= 1 && pulse > 0 && pulse < 1) {
      for (var i = 0; i < 2; i++) {
        final ring = pulse * 1.5 - i * 0.5;
        if (ring <= 0 || ring >= 1) continue;
        final spread = Curves.easeOutCubic.transform(ring);
        final radius = 8 + 30 * spread;
        canvas.drawCircle(
            end, radius, Paint()..color = AppColors.brightBlue.withValues(alpha: 0.28 * (1 - ring) * opacity));
        canvas.drawCircle(end, radius, stroke(AppColors.primary.withValues(alpha: 0.7 * (1 - ring)), 2));
      }
    }

    if (progress > 0 && via.isNotEmpty) {
      // A way along streets: one solid line in a white casing.
      final way = Path()..addPolygon(drawn, false);
      Paint along(Color color, double width) => stroke(color, width)..strokeJoin = StrokeJoin.round;
      canvas.drawPath(way, along(AppColors.brightBlue.withValues(alpha: 0.22), 13));
      canvas.drawPath(way, along(Colors.white, 8));
      canvas.drawPath(way, along(AppColors.primary, 4.5));
    } else if (progress > 0) {
      canvas.drawLine(start, head, stroke(AppColors.brightBlue.withValues(alpha: 0.22), 13));
      canvas.drawLine(start, head, stroke(Colors.white, 8));
      final dashes = stroke(Colors.white, 4)
        ..color = Colors.white.withValues(alpha: opacity)
        ..shader = LinearGradient(colors: [
          AppColors.navy.withValues(alpha: opacity),
          AppColors.brightBlue.withValues(alpha: opacity),
        ]).createShader(Rect.fromPoints(start, end).inflate(1),
            textDirection: end.dx >= start.dx ? TextDirection.ltr : TextDirection.rtl);
      _drawDashes(canvas, size, start, head, dashes);
    }

    void dot(Offset at, double radius, Color color) {
      canvas.drawCircle(at, radius + 3, Paint()..color = Colors.white.withValues(alpha: opacity));
      canvas.drawCircle(at, radius, Paint()..color = color.withValues(alpha: opacity));
    }

    if (progress >= 1) {
      dot(end, 5, AppColors.primary);
    } else if (progress > 0) {
      canvas.drawCircle(head, 14, Paint()..color = AppColors.brightBlue.withValues(alpha: 0.3 * opacity));
      dot(head, 5, AppColors.brightBlue);
    }
  }

  /// Dashes along the part of the line that is on the canvas: zoomed far in, a long line is mostly
  /// outside it.
  void _drawDashes(Canvas canvas, Size size, Offset a, Offset b, Paint paint) {
    final length = (b - a).distance;
    if (length < 1) return;
    final along = (b - a) / length;
    // The stretch of the line near enough to the canvas to show.
    final centre = size.center(Offset.zero) - a;
    final nearest = centre.dx * along.dx + centre.dy * along.dy;
    final reach = size.longestSide + 20;
    const period = _dash + _gap;
    final first = math.max(0.0, ((nearest - reach) / period).floorToDouble() * period);
    final last = math.min(length, nearest + reach);
    for (var at = first; at < last; at += period) {
      canvas.drawLine(a + along * at, a + along * math.min(at + _dash, length), paint);
    }
  }

  @override
  bool shouldRepaint(UniRoutePainter old) =>
      old.ends != ends ||
      !listEquals(old.via, via) ||
      old.progress != progress ||
      old.pulse != pulse ||
      old.opacity != opacity;
}

/// What lies above the pins: the start with its name, and the words halfway along the line.
class UniRouteLabelLayer extends StatelessWidget {
  const UniRouteLabelLayer({super.key, required this.route, required this.draw});

  final UniMapRoute route;
  final Animation<double> draw;

  /// Ends closer on screen than this have no room between them for the words.
  static const double _crowded = 130;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final ends = _onScreen(camera, route);
    final badge = route.badge;
    final delta = ends.to - ends.from;
    // The words lie on the middle of the line. A short line has no room for them there: they stand
    // beside a steep one, on the wider side of the map, and under a flat one (the room's pin stands
    // above its end).
    // Along streets, the middle is that of the way.
    var words = route.path.isEmpty
        ? ends.from + delta / 2
        : _upTo([ends.from, ..._between(camera, route), ends.to], 0.5).last;
    var wordsBy = Alignment.center;
    if (delta.distance < _crowded) {
      if (delta.dy.abs() >= delta.dx.abs()) {
        final right = words.dx <= camera.nonRotatedSize.width / 2;
        words += Offset(right ? 24 : -24, 0);
        wordsBy = right ? Alignment.centerLeft : Alignment.centerRight;
      } else {
        words += const Offset(0, 26);
        wordsBy = Alignment.topCenter;
      }
    }
    // The name goes on the side of the start that the line does not leave by.
    final nameAbove = ends.to.dy > ends.from.dy;
    return IgnorePointer(
      // Map labels sit on the map: very large text would cover what they name. The same words are
      // beside the map at full size.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: AnimatedBuilder(
          animation: draw,
          builder: (context, _) {
            final t = UniMapRoute.drawCurve.transform(draw.value);
            final appear = Curves.easeOutBack.transform((draw.value / 0.4).clamp(0.0, 1.0));
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: ends.from.dx - _StartMark.size / 2,
                  top: ends.from.dy - _StartMark.size / 2,
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * appear,
                    child: Semantics(label: route.fromLabel, child: const _StartMark()),
                  ),
                ),
                _Anchored(
                  at: ends.from + Offset(0, nameAbove ? -_StartMark.size / 2 - 2 : _StartMark.size / 2 + 2),
                  alignment: nameAbove ? Alignment.bottomCenter : Alignment.topCenter,
                  child: Opacity(
                    opacity: appear.clamp(0.0, 1.0),
                    child: ExcludeSemantics(child: _MapLabel(text: route.fromLabel)),
                  ),
                ),
                if (badge != null && draw.value > 0.25)
                  _Anchored(
                    at: words,
                    alignment: wordsBy,
                    child: Opacity(
                      opacity: ((draw.value - 0.25) / 0.35).clamp(0.0, 1.0),
                      // Said by whatever stands beside the map.
                      child: ExcludeSemantics(
                        child: _MapLabel(
                          key: const Key('uni-route-badge'),
                          text: badge(t),
                          icon: Icons.straighten_rounded,
                          strong: true,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// [child] with its [alignment] point at [at], kept inside the map while that point is on it.
class _Anchored extends StatelessWidget {
  const _Anchored({required this.at, required this.alignment, required this.child});

  final Offset at;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
        delegate: _AnchorDelegate(at, alignment),
        child: child,
      );
}

class _AnchorDelegate extends SingleChildLayoutDelegate {
  const _AnchorDelegate(this.at, this.alignment);

  final Offset at;
  final Alignment alignment;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.max(0, constraints.maxWidth - 16));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var x = at.dx - childSize.width * (alignment.x + 1) / 2;
    final y = at.dy - childSize.height * (alignment.y + 1) / 2;
    if (at.dx >= 0 && at.dx <= size.width) {
      x = x.clamp(8.0, math.max(8.0, size.width - childSize.width - 8)).toDouble();
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_AnchorDelegate old) => old.at != at || old.alignment != alignment;
}

/// The university's end of the line.
class _StartMark extends StatelessWidget {
  const _StartMark();

  static const double size = 34;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('uni-route-start'),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, AppColors.navy],
          ),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: const Icon(Icons.school_rounded, size: 17, color: Colors.white),
      );
}

class _MapLabel extends StatelessWidget {
  const _MapLabel({super.key, required this.text, this.icon, this.strong = false});

  final String text;
  final IconData? icon;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: strong ? AppColors.primary.withValues(alpha: 0.5) : p.borderStrong),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: p.primaryText),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w700,
                color: p.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
