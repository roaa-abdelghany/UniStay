// The pixel art of the roommate home: the textured rooms and furniture, drawn once, and a character
// seen from above. Everything is rectangles on whole pixels, so no image files are needed.

import 'dart:math' as math;
import 'dart:ui';

import 'home_map.dart';

class _Brush {
  _Brush(this.canvas);
  final Canvas canvas;
  final _paint = Paint()..isAntiAlias = false;

  void rect(int color, num x, num y, num w, num h) {
    if (w <= 0 || h <= 0) return;
    _paint.color = Color(color);
    canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()), _paint);
  }

  /// A rectangle with a one pixel outline.
  void box(int color, num x, num y, num w, num h, [int outline = 0xFF2B1A16]) {
    rect(outline, x, y, w, h);
    rect(color, x + 1, y + 1, w - 2, h - 2);
  }

  void shadow(num x, num y, num w, num h) => rect(0x40000000, x, y, w, h);
}

/// The rooms, furniture and walls, as one picture of [homeSize].
Picture paintHome() {
  final recorder = PictureRecorder();
  final b = _Brush(Canvas(recorder));
  final random = math.Random(7);
  int next(int n) => random.nextInt(n);

  b.rect(0xFF1D1F2B, 0, 0, homeSize.width, homeSize.height);
  _floors(b, next);
  _kitchen(b);
  _games(b);
  _living(b);
  _chores(b);
  _walls(b);
  return recorder.endRecording();
}

void _floors(_Brush b, int Function(int) next) {
  // Kitchen tiles.
  for (var y = 4; y < 92; y += 8) {
    for (var x = 4; x < 80; x += 8) {
      final dark = ((x - 4) ~/ 8 + (y - 4) ~/ 8).isOdd;
      b.rect(dark ? 0xFF8FC2B4 : 0xFFEFE6D0, x, y, 8, 8);
      b.rect(dark ? 0xFF79AB9E : 0xFFD8CDB4, x, y + 7, 8, 1);
    }
  }
  // Games room carpet.
  b.rect(0xFF58478A, 80, 4, 76, 88);
  for (var i = 0; i < 260; i++) {
    b.rect(next(2) == 0 ? 0xFF6B58A2 : 0xFF483A72, 80 + next(75), 4 + next(86), 1, 2);
  }
  // Living room planks.
  for (var y = 92; y < 178; y += 6) {
    b.rect((y ~/ 6).isOdd ? 0xFFC08850 : 0xFFCD9760, 4, y, 76, 6);
    b.rect(0xFF875A31, 4, y + 5, 76, 1);
    for (var x = 4 + next(20); x < 80; x += 24) {
      b.rect(0xFF875A31, x, y, 1, 5);
    }
    for (var i = 0; i < 6; i++) {
      b.rect(0xFFA9743F, 6 + next(68), y + 1 + next(3), 3, 1);
    }
  }
  // Chores room stone.
  b.rect(0xFF8D8A83, 80, 92, 76, 86);
  for (var y = 92, row = 0; y < 178; y += 11, row++) {
    for (var x = 80 - (row % 2) * 7; x < 156; x += 15) {
      final left = math.max(x, 80), width = math.min(x + 14, 156) - left;
      b.rect(next(2) == 0 ? 0xFFBAB6AC : 0xFFACA89F, left, y, width, math.min(10, 178 - y));
      b.rect(0xFFD2CFC6, left, y, width, 1);
    }
  }
}

void _kitchen(_Brush b) {
  // Fridge.
  b.shadow(10, 10, 20, 30);
  b.box(0xFFC4D2DA, 8, 7, 20, 30, 0xFF4D5C66);
  b.rect(0xFFE8F1F5, 10, 9, 3, 26);
  b.rect(0xFF4D5C66, 9, 19, 18, 1);
  b.rect(0xFF4D5C66, 23, 11, 2, 6);
  b.rect(0xFF4D5C66, 23, 23, 2, 9);
  b.rect(0xFFE2574C, 13, 24, 4, 4);
  b.rect(0xFFF2B632, 18, 28, 4, 3);
  // Counter with stove and sink.
  b.shadow(36, 10, 40, 16);
  b.box(0xFF7B8490, 34, 7, 40, 16);
  for (final x in [38, 48]) {
    b.box(0xFF2C3038, x, 10, 9, 9, 0xFF15171C);
    b.rect(0xFFF0803C, x + 3, 13, 3, 3);
  }
  b.box(0xFFA9DBE8, 60, 10, 11, 9, 0xFF4D5C66);
  b.rect(0xFF4D5C66, 65, 8, 1, 4);
}

void _games(_Brush b) {
  // Chess table.
  b.shadow(100, 20, 42, 42);
  b.box(0xFF8A5A34, 97, 17, 42, 40);
  b.rect(0xFFA9764A, 99, 19, 38, 2);
  b.box(0xFFECD6AA, 102, 23, 32, 28);
  for (var y = 0; y < 8; y++) {
    for (var x = 0; x < 8; x++) {
      if ((x + y).isOdd) b.rect(0xFF8C5A36, 106 + x * 3, 25 + y * 3, 3, 3);
    }
  }
  for (var i = 0; i < 4; i++) {
    b.rect(0xFFFFFFFF, 107 + i * 6, 47, 2, 2);
    b.rect(0xFF111111, 107 + i * 6, 25, 2, 2);
  }
  for (final x in [88, 142]) {
    b.box(0xFFC0603A, x, 31, 8, 12);
  }
}

void _living(_Brush b) {
  // Rug and sofa.
  b.box(0xFFB3463E, 14, 118, 46, 30);
  b.box(0xFFF0C47A, 17, 121, 40, 24, 0xFFB3463E);
  b.box(0xFFB3463E, 19, 123, 36, 20, 0xFFF0C47A);
  for (var x = 23; x < 52; x += 8) {
    b.rect(0xFFF0C47A, x + 2, 130, 2, 6);
    b.rect(0xFFF0C47A, x, 132, 6, 2);
  }
  b.shadow(12, 158, 48, 18);
  b.box(0xFF2F6F8F, 10, 154, 48, 20);
  b.rect(0xFF1F4D66, 11, 167, 46, 6);
  for (final x in [15, 35]) {
    b.box(0xFF5D9FBD, x, 156, 18, 11, 0xFF1F4D66);
    b.rect(0xFF7DBBD4, x + 2, 158, 14, 1);
  }
}

void _chores(_Brush b) {
  // Task board.
  b.shadow(98, 106, 44, 20);
  b.box(0xFF5E3C22, 96, 101, 44, 22);
  b.rect(0xFFC99B62, 98, 103, 40, 18);
  for (final (x, color) in [(101, 0xFFFFF3A0), (113, 0xFFBFE6FF), (125, 0xFFFFC6D6)]) {
    b.rect(color, x, 106, 10, 12);
    b.rect(0xFFC0392B, x + 4, 105, 2, 2);
    b.rect(0xFF7A6A50, x + 2, 110, 6, 1);
    b.rect(0xFF7A6A50, x + 2, 114, 4, 1);
  }
  // Plant.
  b.box(0xFFA4572F, 140, 160, 12, 12);
  for (final (x, y, color) in [(138, 152, 0xFF2F7A3F), (146, 154, 0xFF3F9450), (141, 147, 0xFF58AD5F)]) {
    b.rect(color, x + 1, y, 7, 9);
    b.rect(color, x, y + 2, 9, 5);
  }
}

void _walls(_Brush b) {
  void wall(int x, int y, int w, int h) {
    b.rect(0xFF2B1510, x, y, w, h);
    for (var j = y + 1, row = 0; j < y + h - 1; j += 3, row++) {
      for (var i = x + 1 - (row % 2) * 3; i < x + w - 1; i += 6) {
        final left = math.max(i, x + 1), width = math.min(i + 5, x + w - 1) - left;
        b.rect(0xFF9A5440, left, j, width, math.min(2, y + h - 1 - j));
        b.rect(0xFFB86D55, left, j, width, 1);
      }
    }
  }

  for (final (x, y, w, h) in const [
    (0, 0, 160, 6),
    (0, 176, 160, 6),
    (0, 0, 6, 182),
    (154, 0, 6, 182),
    (77, 0, 6, 48),
    (77, 64, 6, 44),
    (77, 126, 6, 56),
    (0, 89, 26, 6),
    (46, 89, 66, 6),
    (134, 89, 26, 6),
  ]) {
    wall(x, y, w, h);
  }
}

/// How one member looks.
typedef Look = ({int shirt, int hair, int skin});

const looks = <Look>[
  (shirt: 0xFF22A67C, hair: 0xFF3A2417, skin: 0xFFE8B48C),
  (shirt: 0xFFE2703A, hair: 0xFF17110E, skin: 0xFFC98C62),
  (shirt: 0xFFD4537E, hair: 0xFF8B3E1F, skin: 0xFFF0C4A0),
  (shirt: 0xFF378ADD, hair: 0xFFC9A24A, skin: 0xFF8D5A3B),
  (shirt: 0xFF7F77DD, hair: 0xFF2C2C2A, skin: 0xFFE8B48C),
  (shirt: 0xFFE2B632, hair: 0xFF5C3B26, skin: 0xFFC98C62),
];

/// A character standing on [feet]. [step] is 0 or 1 while walking; [facing] shows the face.
void paintCharacter(Canvas canvas, Offset feet, Look look, {int step = 0, bool facing = true}) {
  final b = _Brush(canvas);
  final x = feet.dx.round(), y = feet.dy.round();
  const outline = 0xFF1B1210;
  b.rect(0x4D000000, x - 6, y + 5, 13, 3);
  b.rect(outline, x - 4, y + 2 + (1 - step), 3, 5);
  b.rect(outline, x + 2, y + 2 + step, 3, 5);
  b.rect(outline, x - 6, y - 4, 13, 9);
  b.rect(look.shirt, x - 5, y - 3, 11, 7);
  b.rect(look.skin, x - 5, y + 1 + step, 2, 3);
  b.rect(look.skin, x + 4, y + 2 - step, 2, 3);
  b.rect(outline, x - 5, y - 14, 11, 11);
  b.rect(look.hair, x - 4, y - 13, 9, 9);
  if (facing) {
    b.rect(look.skin, x - 3, y - 10, 7, 6);
    b.rect(outline, x - 2, y - 8, 1, 2);
    b.rect(outline, x + 2, y - 8, 1, 2);
  }
}
