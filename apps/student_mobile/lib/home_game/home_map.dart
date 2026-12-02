// The floor plan of the roommate home, in art pixels: four rooms, the doors between them, where each
// activity happens, and the way from one place to another.

import 'dart:ui';

/// The size of the plan in art pixels.
const homeSize = Size(160, 182);

/// What a member says they are doing. The names are the server's (functions/lib/household.js).
enum HomeStatus { home, studying, sleeping, cooking, cleaning, away }

const _spots = <HomeStatus, List<Offset>>{
  HomeStatus.home: [Offset(30, 116), Offset(54, 134), Offset(24, 138), Offset(62, 108)],
  HomeStatus.studying: [Offset(105, 70), Offset(130, 70), Offset(146, 42), Offset(92, 56)],
  HomeStatus.sleeping: [Offset(24, 160), Offset(44, 160), Offset(66, 164), Offset(18, 168)],
  HomeStatus.cooking: [Offset(46, 36), Offset(64, 38), Offset(34, 52), Offset(20, 50)],
  HomeStatus.cleaning: [Offset(104, 148), Offset(128, 156), Offset(114, 130), Offset(96, 166)],
};

/// Where the [turn]th member doing [status] stands; null for someone who is away.
Offset? spotFor(HomeStatus status, int turn) {
  final spots = _spots[status];
  if (spots == null) return null;
  final spot = spots[turn % spots.length];
  // More members than spots stand a little apart from each other.
  return clampToFloor(spot + Offset(0, 6.0 * (turn ~/ spots.length)));
}

/// Where someone coming home appears.
const entrance = Offset(69, 170);

/// The fridge as drawn, with a margin for a finger, and where someone stands to open it.
const fridgeArea = Rect.fromLTWH(4, 4, 28, 38);
const fridgeFront = Offset(20, 50);

/// The task board, likewise.
const boardArea = Rect.fromLTWH(92, 97, 52, 30);
const boardFront = Offset(118, 134);

const _wallX = 80.0, _wallY = 92.0;

/// 0 kitchen, 1 games, 2 living, 3 chores.
int roomOf(Offset p) => (p.dx < _wallX ? 0 : 1) + (p.dy < _wallY ? 0 : 2);

/// The nearest place to [p] where someone can stand.
Offset clampToFloor(Offset p) {
  var x = p.dx.clamp(13.0, 147.0);
  var y = p.dy.clamp(18.0, 168.0);
  if ((x - _wallX).abs() < 11) x = x < _wallX ? _wallX - 11 : _wallX + 11;
  if ((y - _wallY).abs() < 12) y = y < _wallY ? _wallY - 12 : _wallY + 12;
  return Offset(x, y);
}

/// The two sides of each door, by the pair of rooms it joins.
const _doors = <(int, int), (Offset, Offset)>{
  (0, 1): (Offset(69, 56), Offset(91, 56)),
  (2, 3): (Offset(69, 117), Offset(91, 117)),
  (0, 2): (Offset(36, 80), Offset(36, 104)),
  (1, 3): (Offset(123, 80), Offset(123, 104)),
};

/// The points to walk through from [from] to [to], ending at [to].
List<Offset> routeBetween(Offset from, Offset to) {
  final start = roomOf(from), goal = roomOf(to);
  final came = <int, int>{start: start};
  final queue = [start];
  while (queue.isNotEmpty && !came.containsKey(goal)) {
    final room = queue.removeAt(0);
    for (final (a, b) in _doors.keys) {
      final next = a == room ? b : (b == room ? a : null);
      if (next == null || came.containsKey(next)) continue;
      came[next] = room;
      queue.add(next);
    }
  }
  final way = <Offset>[to];
  for (var room = goal; room != start; room = came[room]!) {
    final before = came[room]!;
    final forward = before < room;
    final (a, b) = _doors[forward ? (before, room) : (room, before)]!;
    way.insertAll(0, forward ? [a, b] : [b, a]);
  }
  return way;
}
