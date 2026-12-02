// The roommate home on screen: the members walk to where their status puts them, and a tap on the
// floor walks "me" there. A tap on the fridge or the task board walks me to it and opens it. Frames
// are drawn only while someone is walking.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'home_art.dart';
import 'home_map.dart';

class HomeMember {
  const HomeMember({required this.id, required this.name, required this.status, this.me = false});
  final String id;
  final String name;
  final HomeStatus status;
  final bool me;
}

class _Walker {
  _Walker(this.at);
  Offset at;
  final List<Offset> way = [];
  /// What to do on getting there.
  VoidCallback? then;
  bool facing = true;
  double walked = 0;
}

class HomeView extends StatefulWidget {
  const HomeView({super.key, required this.members, required this.semanticLabel, this.onFridge, this.onBoard});

  /// In a steady order: it decides each member's look and place.
  final List<HomeMember> members;
  final String semanticLabel;

  /// Called when the fridge is tapped and "me" has walked up to it.
  final VoidCallback? onFridge;

  /// Called when the task board is tapped and "me" has walked up to it.
  final VoidCallback? onBoard;

  @override
  State<HomeView> createState() => HomeViewState();
}

class HomeViewState extends State<HomeView> with SingleTickerProviderStateMixin {
  /// Art pixels a second.
  static const _speed = 34.0;

  final _walkers = <String, _Walker>{};
  final _frame = ValueNotifier(0);
  final _background = paintHome();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _still = false;

  /// Where the member is now, in art pixels; null when not at home.
  @visibleForTesting
  Offset? positionOf(String id) => _walkers[id]?.at;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _place(first: _walkers.isEmpty);
  }

  @override
  void didUpdateWidget(HomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = {for (final m in oldWidget.members) m.id: m.status};
    _place(changed: {
      for (final m in widget.members)
        if (before[m.id] != m.status) m.id,
    });
  }

  /// Puts everyone where their status says. On the [first] build they are already there; later a
  /// change is walked, from the door for someone coming home.
  void _place({bool first = false, Set<String> changed = const {}}) {
    final turns = <HomeStatus, int>{};
    final present = <String>{};
    for (final member in widget.members) {
      final turn = turns.update(member.status, (n) => n + 1, ifAbsent: () => 0);
      final spot = spotFor(member.status, turn);
      if (spot == null) continue;
      present.add(member.id);
      final walker = _walkers[member.id];
      if (walker == null) {
        _walkers[member.id] = _Walker(first ? spot : entrance);
        if (!first) _send(_walkers[member.id]!, spot);
      } else if (changed.contains(member.id)) {
        _send(walker, spot);
      }
    }
    _walkers.removeWhere((id, _) => !present.contains(id));
    _frame.value++;
  }

  void _send(_Walker walker, Offset to, {VoidCallback? then}) {
    walker.way.clear();
    walker.then = null;
    if (_still) {
      walker.at = to;
      walker.facing = true;
      _frame.value++;
      then?.call();
      return;
    }
    walker.then = then;
    walker.way.addAll(routeBetween(walker.at, to));
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    // A long pause between frames does not make anyone jump.
    final seconds = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    var walking = false;
    final arrived = <VoidCallback>[];
    for (final walker in _walkers.values) {
      var reach = _speed * seconds;
      while (walker.way.isNotEmpty && reach > 0) {
        final delta = walker.way.first - walker.at;
        final distance = delta.distance;
        if (distance <= reach) {
          walker.at = walker.way.removeAt(0);
          reach -= distance;
          walker.walked += distance;
        } else {
          walker.at += delta * (reach / distance);
          walker.walked += reach;
          walker.facing = delta.dy >= -delta.dx.abs() / 2;
          reach = 0;
        }
      }
      if (walker.way.isEmpty) {
        walker.facing = true;
        if (walker.then case final then?) arrived.add(then);
        walker.then = null;
      } else {
        walking = true;
      }
    }
    _frame.value++;
    if (!walking) _ticker.stop();
    for (final then in arrived) {
      then();
    }
  }

  void _tap(Offset local, double scale) {
    final me = widget.members.where((m) => m.me).firstOrNull;
    final walker = me == null ? null : _walkers[me.id];
    final at = local / scale;
    if (widget.onFridge != null && fridgeArea.contains(at)) {
      _visit(walker, fridgeFront, () => widget.onFridge?.call());
    } else if (widget.onBoard != null && boardArea.contains(at)) {
      _visit(walker, boardFront, () => widget.onBoard?.call());
    } else if (walker != null) {
      _send(walker, clampToFloor(at));
    }
  }

  /// Walks to [spot] and then [open]s. Someone who is away has nobody to walk there.
  void _visit(_Walker? walker, Offset spot, VoidCallback open) {
    if (walker == null) {
      open();
    } else {
      _send(walker, spot, then: open);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _background.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: AspectRatio(
        aspectRatio: homeSize.aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _tap(details.localPosition, constraints.maxWidth / homeSize.width),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _HomePainter(this, DefaultTextStyle.of(context).style, Directionality.of(context)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomePainter extends CustomPainter {
  _HomePainter(this.state, this.textStyle, this.direction) : super(repaint: state._frame);
  final HomeViewState state;
  final TextStyle textStyle;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / homeSize.width;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    canvas.drawPicture(state._background);
    final members = state.widget.members;
    // Whoever stands lower is drawn over those behind.
    final order = [
      for (var i = 0; i < members.length; i++)
        if (state._walkers[members[i].id] case final walker?) (i, members[i], walker),
    ]..sort((a, b) => a.$3.at.dy.compareTo(b.$3.at.dy));
    for (final (i, _, walker) in order) {
      paintCharacter(
        canvas,
        walker.at,
        looks[i % looks.length],
        step: walker.way.isEmpty ? 0 : (walker.walked ~/ 5) % 2,
        facing: walker.facing,
      );
    }
    canvas.restore();
    // Names over the art, at the screen's resolution.
    for (final (_, member, walker) in order) {
      final text = TextPainter(
        text: TextSpan(
          text: member.name,
          style: textStyle.copyWith(color: const Color(0xFFFFFFFF), fontSize: 11, height: 1.2),
        ),
        textDirection: direction,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 90);
      final centre = Offset(walker.at.dx * scale, (walker.at.dy + 13) * scale);
      final plate = Rect.fromCenter(center: centre, width: text.width + 8, height: text.height + 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(plate, const Radius.circular(4)),
        Paint()..color = const Color(0xA6000000),
      );
      text.paint(canvas, plate.topLeft + const Offset(4, 1));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_HomePainter old) => true;
}
