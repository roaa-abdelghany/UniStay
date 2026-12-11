import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../state/student_state.dart';
import 'recommendations.dart';

/// A horizontal drag that has to be meant: a mouse that slips a few pixels while clicking still
/// clicks. A finger needs the same distance as to scroll, so that a mostly upward or downward drag
/// scrolls the page.
class DeckDragRecognizer extends HorizontalDragGestureRecognizer {
  DeckDragRecognizer({super.debugOwner});

  static const _leastDistance = 8.0;

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved.abs() > math.max(computeHitSlop(pointerDeviceKind, gestureSettings), _leastDistance);
}

/// The recommendations as a stack of cards: the front one is swiped to either side (or sent there
/// with the button on its photo) to refuse it, and the next one takes its place. Undo and redo
/// move cards back and forth. With reduced motion everything happens without movement. Everything
/// of the deck lies on its cards: nothing is added under them.
///
/// The deck shows what it is given. A refusal, an undo and a redo are asked of the caller, which
/// answers with the new [picks] and the [move] that led to them.
class RecommendationDeck extends StatefulWidget {
  const RecommendationDeck({
    super.key,
    required this.picks,
    this.campus,
    this.onSaveTap,
    this.onOpen,
    this.onRefuse,
    this.onUndo,
    this.onRedo,
    this.move,
    this.refused = 0,
    this.passed = 0,
    this.onShowHidden,
  });

  /// As wide as the deck grows, so that its cards keep a card's shape on a wide screen.
  static const maxWidth = 440.0;

  /// How far each card behind the front one is shifted up and towards the end side.
  static const peek = 14.0;

  /// The room the cards behind take above the front card and at its end side.
  static const room = peek * 2;

  final List<RecommendedListing> picks;
  final String? campus;
  final ValueChanged<String>? onSaveTap;
  final ValueChanged<String>? onOpen;
  final bool Function(Property property, int side)? onRefuse;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final DeckMove? move;
  final int refused;
  final int passed;
  final VoidCallback? onShowHidden;

  @override
  State<RecommendationDeck> createState() => _RecommendationDeckState();
}

/// A refused card on its way off the screen.
class _Leaving {
  _Leaving(this.pick,
      {required this.side, required this.from, required this.depth, required this.mark, required this.controller});

  final RecommendedListing pick;
  final int side;

  /// How far from the middle it was when it was let go.
  final double from;

  /// How far back it still was, if it had not finished moving up.
  final double depth;

  /// How strongly its "Not interested" mark showed then.
  final double mark;
  final AnimationController controller;

  /// A card the finger sent goes on at speed; one a button sent first gathers it.
  Curve get curve => from == 0 ? Curves.easeInOutCubic : Curves.easeOut;
}

class _RecommendationDeckState extends State<RecommendationDeck>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  // Scrolled out of sight it stays as it is, instead of appearing anew on the way back.
  @override
  bool get wantKeepAlive => true;

  /// The cards drawn: three to be seen, and the one that fades in as they move up.
  static const _drawn = 4;

  /// A swipe at least this fast refuses however short it is (logical pixels a second).
  static const _flingVelocity = 700.0;

  static const _spring = SpringDescription(mass: 1, stiffness: 600, damping: 34);
  static const _flyDuration = Duration(milliseconds: 280);
  static const _riseDuration = Duration(milliseconds: 260);
  static const _returnDuration = Duration(milliseconds: 300);

  /// How far the front card is from its place, to the side.
  late final _x = AnimationController.unbounded(vsync: this);

  /// How many places further back than their own the cards still are, while they move up (or down).
  late final _shift = AnimationController.unbounded(vsync: this);

  /// The cards appearing.
  late final _enter = AnimationController(vsync: this, duration: _returnDuration);
  late final _motion = Listenable.merge([_x, _shift, _enter]);

  final _leaving = <_Leaving>[];
  final _focus = FocusNode(debugLabel: 'recommendation deck');
  bool _focusShown = false;
  bool _appeared = false;

  /// The listing under the finger, and one refused that the caller has not yet taken away.
  String? _dragged;
  String? _pending;

  /// The finger is past the distance that refuses.
  bool _past = false;

  /// The cards behind move up as the front one moves away. Not while a card flies back in.
  bool _follows = true;

  int? _seenMove;
  double _width = 320;

  bool get _still => reduceMotionOf(context);

  /// How far a card must be dragged to be refused.
  double get _threshold => (_width * 0.3).clamp(72.0, 130.0).toDouble();

  /// How far towards being refused the front card is, 0 to 1.
  double get _pull => math.min(1, _x.value.abs() / _threshold);

  /// Far enough from the middle to be off the screen.
  double get _away => MediaQuery.sizeOf(context).width / 2 + _width;

  /// How tall a card's photo is.
  double get _photoHeight => (_width * 0.6).clamp(0.0, 240.0).toDouble();

  RecommendedListing? get _front => widget.picks.firstOrNull;

  /// The side the button and the keys send a card to: the start side of the layout.
  int get _startSide => Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  @override
  void initState() {
    super.initState();
    // A move made before the deck was there is not shown again.
    _seenMove = widget.move?.serial;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still) {
      _enter.value = 1;
      _x.value = 0;
      _shift.value = 0;
    } else if (!_appeared) {
      _enter.forward();
    }
    _appeared = true;
  }

  @override
  void didUpdateWidget(covariant RecommendationDeck old) {
    super.didUpdateWidget(old);
    _pending = null;
    final ids = {for (final pick in widget.picks) pick.property.id};
    // A card that is back is no longer on its way out.
    final returning = <String, double>{};
    _leaving.removeWhere((card) {
      final id = card.pick.property.id;
      if (!ids.contains(id)) return false;
      returning[id] = _leavingX(card);
      card.controller.dispose();
      return true;
    });
    final before = old.picks.firstOrNull?.property.id;
    final after = _front?.property.id;
    final move = widget.move;
    final moved = move != null && move.serial != _seenMove;
    _seenMove = move?.serial;
    if (moved && move.kind != DeckMoveKind.undone) {
      final gone = old.picks.where((pick) => pick.property.id == move.listingId).firstOrNull;
      if (gone != null && !ids.contains(move.listingId)) {
        _sendAway(gone, move.side, wasFront: move.listingId == before);
        return;
      }
    } else if (moved && after == move.listingId && before != after) {
      _bringBack(move.side, from: returning[after], overAnother: before != null);
      return;
    }
    // The list changed by itself: whatever was under the finger or on its way is let go.
    if (before != after) _replace(wasEmpty: before == null);
  }

  void _rest() {
    _dragged = null;
    _follows = true;
    _x.value = 0;
    _shift.value = 0;
  }

  void _replace({required bool wasEmpty}) {
    _rest();
    if (!_still) _enter.forward(from: wasEmpty ? 0 : 0.35);
  }

  void _sendAway(RecommendedListing pick, int side, {required bool wasFront}) {
    final from = wasFront ? _x.value : 0.0;
    final pull = wasFront && _follows ? _pull : 0.0;
    final depth = wasFront ? math.max(0.0, _shift.value) : 0.0;
    if (wasFront) {
      // The cards behind go on from where the drag had brought them.
      final shift = (1 + _shift.value - pull).clamp(0.0, 2.0).toDouble();
      _rest();
      if (!_still && _front != null) {
        _shift.value = shift;
        _shift.animateTo(0, duration: _riseDuration, curve: Curves.easeOutCubic);
      }
    }
    if (_still) return;
    if (_front == null) _enter.forward(from: 0);
    // Only the latest few are followed on their way out.
    if (_leaving.length >= 3) _leaving.removeAt(0).controller.dispose();
    final controller = AnimationController(vsync: this, duration: _flyDuration);
    final card = _Leaving(pick, side: side, from: from, depth: depth, mark: pull, controller: controller);
    _leaving.add(card);
    controller.forward().then((_) {
      if (!mounted) return;
      setState(() => _leaving.remove(card));
      controller.dispose();
    });
  }

  void _bringBack(int side, {double? from, required bool overAnother}) {
    _rest();
    if (_still) return;
    _enter.value = 1;
    _follows = false;
    _x.value = from ?? side * _away;
    _x.animateTo(0, duration: _returnDuration, curve: Curves.easeOutCubic).then((_) => _follows = true);
    // The card that was in front steps back to make room.
    if (overAnother) {
      _shift.value = -1;
      _shift.animateTo(0, duration: _riseDuration, curve: Curves.easeOutCubic);
    }
  }

  void _dragStart(String id) {
    if (id == _pending) return;
    _dragged = id;
    _x.stop();
    // Caught on its way back in: the cards behind now follow the finger.
    if (!_follows) {
      _follows = true;
      _shift.value = 0;
    }
    _past = _x.value.abs() >= _threshold;
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (_dragged == null || _dragged != _front?.property.id) return;
    _x.value += details.primaryDelta ?? 0;
    final past = _x.value.abs() >= _threshold;
    if (past && !_past) _buzz();
    _past = past;
  }

  /// A short tap under the finger where phones can give one.
  void _buzz() {
    final phone = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    if (phone) HapticFeedback.mediumImpact();
  }

  void _dragEnd(DragEndDetails details) {
    final id = _dragged;
    _dragged = null;
    final front = _front;
    if (id == null || front == null || front.property.id != id) return;
    final x = _x.value;
    final velocity = details.primaryVelocity ?? 0;
    final flung = velocity.abs() >= _flingVelocity;
    // A fling decides by its direction: back towards the middle keeps the card.
    final away = flung ? x * velocity > 0 && x.abs() > 16 : x.abs() >= _threshold;
    if (away && _refuse(front, x < 0 ? -1 : 1)) return;
    _springBack(velocity);
  }

  void _dragCancel() {
    if (_dragged == null) return;
    _dragged = null;
    _springBack(0);
  }

  void _springBack(double velocity) {
    if (_still) {
      _x.value = 0;
      return;
    }
    _x.animateWith(SpringSimulation(_spring, _x.value, 0, velocity,
        snapToEnd: true, tolerance: const Tolerance(distance: 0.5, velocity: 20)));
  }

  bool _refuse(RecommendedListing pick, int side) {
    final refuse = widget.onRefuse;
    final id = pick.property.id;
    if (refuse == null || id == _pending || !refuse(pick.property, side)) return false;
    _pending = id;
    return true;
  }

  void _refuseFront([int? side]) {
    final front = _front;
    if (front == null) return;
    _dragged = null;
    _refuse(front, side ?? _startSide);
  }

  void _openFront() {
    final front = _front;
    if (front == null) return;
    widget.onOpen?.call(front.property.id);
    openRecommendation(context, front.property);
  }

  @override
  void dispose() {
    for (final card in _leaving) {
      card.controller.dispose();
    }
    _x.dispose();
    _shift.dispose();
    _enter.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final undo = widget.onUndo;
    final redo = widget.onRedo;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.delete, includeRepeats: false): _refuseFront,
        const SingleActivator(LogicalKeyboardKey.backspace, includeRepeats: false): _refuseFront,
        if (undo != null) ...{
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true, includeRepeats: false): undo,
          const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, includeRepeats: false): undo,
        },
        if (redo != null) ...{
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true, includeRepeats: false): redo,
          const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true, includeRepeats: false): redo,
          const SingleActivator(LogicalKeyboardKey.keyY, control: true, includeRepeats: false): redo,
        },
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: RecommendationDeck.maxWidth),
          child: LayoutBuilder(
            builder: (context, box) {
              _width = math.max(box.maxWidth - RecommendationDeck.room, 0);
              return Padding(
                padding: const EdgeInsetsDirectional.only(
                    top: RecommendationDeck.room, end: RecommendationDeck.room),
                child: _cards(context),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _cards(BuildContext context) {
    final front = _front;
    final count = math.min(widget.picks.length, _drawn);
    final stack = _DeckStack(
      children: [
        if (front == null)
          _Slot(
            key: const ValueKey('deck-end'),
            kind: _SlotKind.sizer,
            // With no cards behind it, it stands in the middle of the deck's room.
            child: Transform.translate(
              offset: Offset(
                RecommendationDeck.peek * (Directionality.of(context) == TextDirection.rtl ? -1 : 1),
                -RecommendationDeck.peek,
              ),
              child: FadeTransition(
                opacity: _enter,
                child: _EndCard(passed: widget.passed, onUndo: widget.onUndo, onShowHidden: widget.onShowHidden),
              ),
            ),
          ),
        // The farthest first, so that each lies over the ones behind it.
        for (var i = count - 1; i >= 0; i--) _card(context, widget.picks[i], index: i),
        for (final card in _leaving) _card(context, card.pick, leaving: card),
      ],
    );
    final focusable = FocusableActionDetector(
      focusNode: _focus,
      enabled: front != null,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false): _SideIntent(-1),
        SingleActivator(LogicalKeyboardKey.arrowRight, includeRepeats: false): _SideIntent(1),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _openFront()),
        _SideIntent: CallbackAction<_SideIntent>(onInvoke: (intent) => _refuseFront(intent.side)),
      },
      onShowFocusHighlight: (shown) => setState(() => _focusShown = shown),
      child: stack,
    );
    final deck = Stack(
      clipBehavior: Clip.none,
      children: [
        focusable,
        // Over the lower edge of the front card's photo. They stay in place while cards pass under
        // them, so that the same spot undoes or refuses again.
        if (front != null && widget.onRefuse != null)
          PositionedDirectional(
            start: _Controls.inset,
            end: _Controls.inset,
            top: math.max(_photoHeight - _Controls.height - _Controls.inset, 0),
            child: _Controls(
              onUndo: widget.onUndo,
              onRefuse: _refuseFront,
              onRedo: widget.onRedo,
              position: widget.refused + 1,
              total: widget.refused + widget.picks.length,
            ),
          ),
      ],
    );
    if (_still) return deck;
    // Cards differ in height: what is below moves to its new place instead of jumping there.
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: deck,
    );
  }

  double _leavingX(_Leaving card) =>
      card.from + (card.side * _away - card.from) * card.curve.transform(card.controller.value);

  /// One card, at its place in the stack (0 in front) or on its way out. It is built the same way
  /// in every place, so that it stays the same widget as it moves between them.
  Widget _card(BuildContext context, RecommendedListing pick, {int index = 0, _Leaving? leaving}) {
    final front = leaving == null && index == 0;
    final still = _still;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    final width = _width;
    final photoHeight = _photoHeight;
    final motion = leaving?.controller ?? _motion;

    double depth() {
      if (leaving != null) return leaving.depth * (1 - leaving.controller.value);
      if (still) return index.toDouble();
      final pull = front || !_follows ? 0.0 : _pull;
      return math.max(0, index + _shift.value - pull);
    }

    double x() {
      if (leaving != null) return _leavingX(leaving);
      return front && !still ? _x.value : 0;
    }

    final actions = !front || widget.onRefuse == null
        ? null
        : {
            CustomSemanticsAction(label: context.l10n.recNotInterested): _refuseFront,
            if (widget.onUndo case final undo?) CustomSemanticsAction(label: context.l10n.commonUndo): undo,
            if (widget.onRedo case final redo?) CustomSemanticsAction(label: context.l10n.recRedo): redo,
          };

    final card = RecommendationCard(
      front: front,
      pick: pick,
      photoHeight: photoHeight,
      campus: widget.campus,
      onSaveTap: widget.onSaveTap,
      onOpen: widget.onOpen,
      semanticActions: actions,
      overlay: AnimatedBuilder(
        animation: motion,
        builder: (context, _) {
          final t = leaving?.controller.value ?? 0;
          final mark = leaving != null
              ? math.max(leaving.mark, math.min(1.0, t * 3))
              : front
                  ? _pull
                  : 0.0;
          return _CardOverlay(
            veil: (depth() * 0.3).clamp(0.0, 0.6).toDouble(),
            mark: mark,
            side: leaving?.side ?? (_x.value < 0 ? -1 : 1),
            markTop: math.max(photoHeight / 2 - 24, 0),
            focused: front && _focusShown,
          );
        },
      ),
    );

    return _Slot(
      key: ValueKey('deck-card-${pick.property.id}'),
      kind: leaving != null
          ? _SlotKind.natural
          : front
              ? _SlotKind.sizer
              : _SlotKind.fill,
      child: RawGestureDetector(
        excludeFromSemantics: true,
        gestures: {
          if (front && widget.onRefuse != null)
            DeckDragRecognizer: GestureRecognizerFactoryWithHandlers<DeckDragRecognizer>(
              () => DeckDragRecognizer(debugOwner: this),
              (recognizer) => recognizer
                ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                ..onStart = ((_) => _dragStart(pick.property.id))
                ..onUpdate = _dragUpdate
                ..onEnd = _dragEnd
                ..onCancel = _dragCancel,
            ),
        },
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, child) {
            final back = depth();
            final side = x();
            final t = leaving?.controller.value ?? 0;
            final appear = leaving != null || still ? 1.0 : Curves.easeOutCubic.transform(_enter.value);
            // The cards behind spread out from under the front one as the deck appears.
            final spread = leaving != null || still ? 1.0 : Curves.easeOutBack.transform(_enter.value);
            final fade = leaving == null ? 1.0 : 1 - ((t - 0.6) / 0.4).clamp(0.0, 1.0);
            return Opacity(
              opacity: (math.min(1.0, math.max(0.0, 3 - back)) * appear * fade).clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                offset: Offset(
                  direction * RecommendationDeck.peek * back * spread + side,
                  -RecommendationDeck.peek * back * spread + side.abs() * 0.05 + (1 - appear) * 18,
                ),
                child: Transform.scale(
                  scale: 1 - 0.045 * back,
                  alignment: AlignmentDirectional.topEnd,
                  child: Transform.rotate(
                    // Tilts the way it goes, as a card held at its lower edge would.
                    angle: width == 0 ? 0 : (side / width).clamp(-1.0, 1.0) * 0.14,
                    alignment: Alignment.bottomCenter,
                    child: child,
                  ),
                ),
              ),
            );
          },
          child: IgnorePointer(
            ignoring: !front,
            child: ExcludeSemantics(
              excluding: !front,
              child: ExcludeFocus(
                excluding: !front,
                // Only the front card's photo flies to the listing's page.
                child: HeroMode(enabled: front, child: card),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SideIntent extends Intent {
  const _SideIntent(this.side);
  final int side;
}

/// What lies over a card: the shade of one behind, the "Not interested" mark that comes in as a card
/// is moved away, and the ring of the keyboard focus.
class _CardOverlay extends StatelessWidget {
  const _CardOverlay({
    required this.veil,
    required this.mark,
    required this.side,
    required this.markTop,
    required this.focused,
  });

  final double veil;
  final double mark;
  final int side;
  final double markTop;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final shade = context.isDark ? Colors.black : AppColors.slate300;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (veil > 0) ColoredBox(color: shade.withValues(alpha: veil)),
        if (mark > 0)
          ExcludeSemantics(
            key: const ValueKey('deck-mark'),
            child: Opacity(
              opacity: mark.clamp(0.0, 1.0).toDouble(),
              child: ColoredBox(
                color: AppColors.rose500.withValues(alpha: 0.12),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, markTop, 16, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    // Leans against the way the card goes.
                    child: Transform.rotate(
                      angle: side * -0.12,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.rose600,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12)],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.thumb_down_alt_rounded, size: 20, color: Colors.white),
                              const SizedBox(width: 8),
                              Text(context.l10n.recNotInterested,
                                  style: const TextStyle(
                                      fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (focused)
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(RecommendationCard.radius),
              border: Border.all(color: context.palette.primaryText, width: 3),
            ),
          ),
      ],
    );
  }
}

/// The position in the deck at the start side, and undo, "Not interested" and redo at the end side.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.onUndo,
    required this.onRefuse,
    required this.onRedo,
    required this.position,
    required this.total,
  });

  /// The room from the card's edges, and the height: that of a button.
  static const inset = 8.0;
  static const height = 48.0;

  final VoidCallback? onUndo;
  final VoidCallback onRefuse;
  final VoidCallback? onRedo;
  final int position;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            // Read out when it changes, so that a screen reader hears that the card did.
            child: Semantics(
              key: const ValueKey('deck-counter'),
              container: true,
              liveRegion: true,
              label: l.recPositionLabel(position, total),
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      // Dark enough for white text over any photo.
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(l.recPosition(position, total),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        ),
        _DeckButton(
          key: const ValueKey('deck-undo'),
          icon: Icons.undo_rounded,
          label: l.commonUndo,
          color: p.primaryText,
          onPressed: onUndo,
        ),
        const SizedBox(width: inset),
        _DeckButton(
          key: const ValueKey('deck-refuse'),
          icon: Icons.close_rounded,
          label: l.recNotInterested,
          color: p.dangerText,
          onPressed: onRefuse,
        ),
        const SizedBox(width: inset),
        _DeckButton(
          key: const ValueKey('deck-redo'),
          icon: Icons.redo_rounded,
          label: l.recRedo,
          color: p.primaryText,
          onPressed: onRedo,
        ),
      ],
    );
  }
}

/// A round button that gives way a little while pressed.
class _DeckButton extends StatefulWidget {
  const _DeckButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  static const size = _Controls.height;

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onPressed;

  @override
  State<_DeckButton> createState() => _DeckButtonState();
}

class _DeckButtonState extends State<_DeckButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onPressed != null;
    final still = reduceMotionOf(context);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: AnimatedScale(
          scale: _pressed && enabled && !still ? 0.86 : 1,
          duration: motionDuration(context, const Duration(milliseconds: 150)),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            // One that does nothing is faded, and still to be made out over a photo.
            opacity: enabled ? 1 : 0.7,
            duration: motionDuration(context, const Duration(milliseconds: 200)),
            child: Material(
              color: p.surface,
              elevation: enabled ? 3 : 0,
              shadowColor: Colors.black.withValues(alpha: 0.35),
              shape: CircleBorder(side: BorderSide(color: p.borderStrong)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onPressed,
                onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
                child: SizedBox.square(
                  dimension: _DeckButton.size,
                  child: Icon(widget.icon, size: _DeckButton.size * 0.5, color: widget.color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What is left once every card of the deck is refused.
class _EndCard extends StatelessWidget {
  const _EndCard({required this.passed, required this.onUndo, required this.onShowHidden});

  final int passed;
  final VoidCallback? onUndo;
  final VoidCallback? onShowHidden;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    const bold = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(RecommendationCard.radius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.primarySoft, p.surface],
        ),
        border: Border.all(color: p.borderStrong),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.primary, AppColors.brightBlue],
              ),
            ),
            child: const Icon(Icons.done_all_rounded, size: 30, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text(l.recEndTitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.textPrimary)),
          const SizedBox(height: 6),
          Text(l.recHiddenCount(passed),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textBody)),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('deck-end-undo'),
                onPressed: onUndo,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: Text(l.commonUndo, style: bold),
              ),
              TextButton.icon(
                onPressed: onShowHidden,
                style: TextButton.styleFrom(foregroundColor: p.primaryText, minimumSize: const Size(48, 48)),
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: Text(l.recShowAgain, style: bold),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How a card of the stack is sized: [sizer] decides the stack's height, [fill] is given that
/// height, and [natural] keeps its own.
enum _SlotKind { sizer, fill, natural }

class _SlotData extends ContainerBoxParentData<RenderBox> {
  _SlotKind kind = _SlotKind.sizer;
}

class _Slot extends ParentDataWidget<_SlotData> {
  const _Slot({super.key, required this.kind, required super.child});

  final _SlotKind kind;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _SlotData;
    if (data.kind == kind) return;
    data.kind = kind;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _DeckStack;
}

/// Cards on top of one another, as wide as the room and as tall as the front one. A [Stack] would
/// need the front card to be a different widget from the others, which would build it anew as it
/// moves up.
class _DeckStack extends MultiChildRenderObjectWidget {
  const _DeckStack({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderDeckStack();
}

class _RenderDeckStack extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _SlotData>, RenderBoxContainerDefaultsMixin<RenderBox, _SlotData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SlotData) child.parentData = _SlotData();
  }

  RenderBox? get _sizer {
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _SlotData;
      if (data.kind == _SlotKind.sizer) return child;
      child = data.nextSibling;
    }
    return null;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final sizer = _sizer;
    final own = BoxConstraints.tightFor(width: width);
    sizer?.layout(own, parentUsesSize: true);
    final height = sizer?.size.height ?? 0;
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _SlotData;
      if (child != sizer) {
        child.layout(data.kind == _SlotKind.fill ? BoxConstraints.tight(Size(width, height)) : own);
      }
      child = data.nextSibling;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final height = _sizer?.getDryLayout(BoxConstraints.tightFor(width: constraints.maxWidth)).height ?? 0;
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
