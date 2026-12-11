import 'package:flutter/material.dart';

/// Soft, misty campus skyline from the splash screen (viewBox 430 x 220).
class CampusIllustration extends StatelessWidget {
  const CampusIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Opacity(
      opacity: dark ? 0.3 : 1,
      child: AspectRatio(
        aspectRatio: 430 / 220,
        child: CustomPaint(painter: _CampusPainter(showMist: !dark)),
      ),
    );
  }
}

class _CampusPainter extends CustomPainter {
  _CampusPainter({required this.showMist});
  final bool showMist;

  static const _roofTop = Color(0xFFCCE1FA);
  static const _roofBottom = Color(0xFFDAEAFB);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 430, size.height / 220);

    void roof(List<Offset> pts) {
      final path = Path()..addPolygon(pts, true);
      final b = path.getBounds();
      canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_roofTop, _roofBottom],
          ).createShader(b),
      );
    }

    void wall(double x, double y, double w, double h) {
      final r = Rect.fromLTWH(x, y, w, h);
      canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE4F0FC), Color(0xE0ECF4FD), Color(0x00F5F9FF)],
            stops: [0, 0.55, 1],
          ).createShader(r),
      );
    }

    void windows(List<List<double>> rects, {double opacity = 0.9, double r = 1.5}) {
      final p = Paint()..color = Colors.white.withValues(alpha: opacity);
      for (final w in rects) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w[0], w[1], w[2], w[3]), Radius.circular(w.length > 4 ? w[4] : r)),
          p,
        );
      }
    }

    List<List<double>> grid(List<double> xs, List<double> ys, double w, double h) =>
        [for (final y in ys) for (final x in xs) [x, y, w, h]];

    // 1. Far-left pitched house.
    roof(const [Offset(-14, 114), Offset(22, 88), Offset(64, 114)]);
    wall(-4, 114, 64, 106);
    windows(grid([6, 24, 42], [126, 146], 11, 13));
    // 2. Left-centre hipped roof.
    roof(const [Offset(65, 111), Offset(85, 89), Offset(127, 89), Offset(148, 111)]);
    wall(71, 111, 71, 109);
    windows(grid([81, 101, 121], [122, 142], 11, 13), opacity: 0.92);
    // 3. Lower gabled cottage.
    roof(const [Offset(142, 134), Offset(174, 113), Offset(206, 134)]);
    wall(148, 134, 52, 86);
    windows(grid([159, 179], [145], 10, 12));
    // 4. Mid pitched house.
    roof(const [Offset(203, 121), Offset(231, 98), Offset(259, 121)]);
    wall(208, 121, 46, 99);
    windows(grid([217, 235], [132, 151], 10, 12));
    // 5. Spire tower.
    canvas.drawLine(
      const Offset(283, 24),
      const Offset(283, 42),
      Paint()
        ..color = const Color(0xFFC9DFFA)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    roof(const [Offset(258, 83), Offset(283, 39), Offset(308, 83)]);
    wall(261, 83, 44, 137);
    windows([
      [270, 95, 9, 15, 4.5],
      [287, 95, 9, 15, 4.5],
      ...grid([270, 287], [118, 139], 9, 13),
    ], opacity: 0.94);
    // 6. Small house right of tower.
    roof(const [Offset(306, 124), Offset(328, 104), Offset(350, 124)]);
    wall(310, 124, 36, 96);
    windows(grid([317, 331], [135, 153], 8.5, 11));
    // 7. Far-right taller building.
    roof(const [Offset(348, 98), Offset(367, 74), Offset(407, 74), Offset(427, 98)]);
    wall(353, 98, 69, 122);
    windows(grid([363, 382, 401], [109, 129, 149], 11, 13), opacity: 0.92);
    // 8. Edge continuation.
    roof(const [Offset(421, 126), Offset(436, 110), Offset(448, 126)]);
    wall(423, 126, 16, 94);

    if (showMist) {
      const mist = Rect.fromLTWH(0, 128, 430, 92);
      canvas.drawRect(
        mist,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00F6FAFF), Color(0x73F1F7FF), Color(0xEBF1F7FF), Color(0xFFF3F8FF)],
            stops: [0, 0.42, 0.78, 1],
          ).createShader(mist),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CampusPainter old) => old.showMist != showMist;
}
