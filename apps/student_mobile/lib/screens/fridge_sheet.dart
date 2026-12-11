import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../home_game/pixel_food.dart';
import '../state/roommate_cubit.dart';
import 'alarm_screens.dart';

/// Opens the shared fridge over the home.
Future<void> openFridge(BuildContext context) {
  final cubit = context.read<RoommateCubit>();
  // What roommates put in since the home was read.
  cubit.refresh();
  return showModalCard<void>(
    context,
    title: context.l10n.fridgeTitle,
    builder: (_) => FridgeSheet(cubit: cubit),
  );
}

// The inside of the fridge is lit, in dark mode too.
const _ink = Color(0xFF1C2B36);
const _frame = Color(0xFF4D5C66);

/// What is in the fridge, drawn in pixel art on a shelf for everyone, one for my own and one for my
/// roommates' own, with the box to put something in. A tap on a drawing shows what may be done.
class FridgeSheet extends StatefulWidget {
  const FridgeSheet({super.key, required this.cubit});

  final RoommateCubit cubit;

  @override
  State<FridgeSheet> createState() => _FridgeSheetState();
}

class _FridgeSheetState extends State<FridgeSheet> {
  final _name = TextEditingController();
  bool _shared = false;
  bool _adding = false;

  /// The id of the item whose actions show.
  String? _chosen;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _try(Future<bool> change) async {
    if (await change || !mounted) return;
    showToast(context, context.l10n.fridgeFailed, ToastType.error);
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty || _adding) return;
    setState(() => _adding = true);
    final saved = await widget.cubit.addToFridge(name, shared: _shared);
    if (!mounted) return;
    setState(() => _adding = false);
    if (saved) {
      _name.clear();
    } else {
      showToast(context, context.l10n.fridgeFailed, ToastType.error);
    }
  }

  /// A roommate's item leaves the fridge for everyone, so it is asked about first.
  Future<void> _usedUp(FridgeItem item) async {
    final l = context.l10n;
    final sure = await showConfirmDialog(
      context,
      title: l.fridgeUsedUpTitle(item.name),
      message: l.fridgeUsedUpBody,
      confirmLabel: l.fridgeUsedUp,
    );
    if (sure && mounted) await _try(widget.cubit.removeFridgeItem(item.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return BlocBuilder<RoommateCubit, RoommateState>(
      bloc: widget.cubit,
      builder: (_, state) {
        final home = state.home;
        if (home == null) return const SizedBox.shrink();
        final names = {for (final m in home.members) m.id: m.name};
        final shelves = [
          (l.fridgeForEveryone, const Color(0xFF2E7D6B), [for (final i in home.fridge) if (i.shared) i]),
          (l.fridgeYours, const Color(0xFF1D5FC0), [for (final i in home.fridge) if (!i.shared && i.mine) i]),
          (l.fridgeTheirs, const Color(0xFF9A4A22), [for (final i in home.fridge) if (!i.shared && !i.mine) i]),
        ];
        final full = home.fridge.where((i) => i.mine).length >= FridgeItem.mostOwn;
        final motion = !MediaQuery.disableAnimationsOf(context);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('fridge-input'),
                      controller: _name,
                      enabled: !full,
                      maxLength: FridgeItem.longestName,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _add(),
                      decoration: InputDecoration(
                        hintText: l.fridgeAddHint,
                        counterText: '',
                        filled: true,
                        fillColor: p.surfaceMuted,
                        // The drawing the item will have.
                        prefixIcon: _name.text.trim().isEmpty
                            ? null
                            : Padding(
                                padding: const EdgeInsets.all(8),
                                child: PixelArt(foodArt[foodFor(_name.text)]!, size: 28),
                              ),
                        prefixIconConstraints: const BoxConstraints(maxWidth: 44, maxHeight: 44),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('fridge-add'),
                    tooltip: l.fridgeAdd,
                    onPressed: full || _adding ? null : _add,
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48)),
                    icon: _adding
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilterChip(
                  key: const Key('fridge-shared'),
                  label: Text(l.fridgeForEveryone),
                  selected: _shared,
                  onSelected: (value) => setState(() => _shared = value),
                ),
              ),
              if (full)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(l.fridgeFull, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                ),
              const SizedBox(height: 12),
              _Doors(
                motion: motion,
                child: _Inside(
                  child: AnimatedSize(
                    duration: motion ? const Duration(milliseconds: 220) : Duration.zero,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (home.fridge.isEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(l.fridgeEmpty,
                                textAlign: TextAlign.center, style: const TextStyle(color: _ink)),
                          ),
                          const _Shelf(),
                          const SizedBox(height: 48),
                          const _Shelf(),
                        ],
                        for (final (title, color, items) in shelves)
                          if (items.isNotEmpty) ..._shelfOf(context, title, color, items, names, motion),
                      ],
                    ),
                  ),
                ),
              ),
              if (!(home.alarm?.open ?? false)) ...[
                const SizedBox(height: 12),
                AlarmButton(
                  onPressed: home.members.length < 2
                      ? null
                      : () => raiseAlarm(context, widget.cubit, beforeSounding: () => Navigator.of(context).pop()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// A labelled shelf, in as many rows as its items need.
  List<Widget> _shelfOf(BuildContext context, String title, Color color, List<FridgeItem> items,
      Map<String, String> names, bool motion) {
    // Fewer to a row where text is large.
    final across = MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : 3;
    return [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: color, border: Border.all(color: _ink, width: 2)),
          child: Text(title,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
      ),
      for (var start = 0; start < items.length; start += across) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = start; i < start + across; i++)
              Expanded(
                child: i < items.length
                    ? _Slot(
                        key: ValueKey(items[i].id),
                        item: items[i],
                        owner: names[items[i].ownerId] ?? '',
                        chosen: _chosen == items[i].id,
                        motion: motion,
                        onTap: () => setState(() => _chosen = _chosen == items[i].id ? null : items[i].id),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
        const _Shelf(),
        for (final item in items.skip(start).take(across))
          if (item.id == _chosen) _details(context, item, names[item.ownerId] ?? ''),
      ],
    ];
  }

  /// What the chosen item is and what may be done with it, under its shelf.
  Widget _details(BuildContext context, FridgeItem item, String owner) {
    final l = context.l10n;
    final whose = item.mine
        ? l.fridgeFromYou
        : (item.shared ? l.fridgeFrom(owner) : l.fridgeOwnedBy(owner));
    final style = OutlinedButton.styleFrom(
      foregroundColor: _ink,
      backgroundColor: Colors.white,
      side: const BorderSide(color: _ink, width: 2),
      shape: const RoundedRectangleBorder(),
      minimumSize: const Size(48, 40),
    );
    return _Reveal(
      child: Container(
        key: const Key('fridge-details'),
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFFFF6D8), border: Border.all(color: _ink, width: 2)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.name, style: const TextStyle(fontWeight: FontWeight.w800, color: _ink)),
            Text(whose, style: const TextStyle(fontSize: 12, color: Color(0xFF43545F))),
            if (item.mine || item.shared) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (item.mine) ...[
                    OutlinedButton.icon(
                      key: Key('fridge-share-${item.id}'),
                      style: style,
                      icon: Icon(item.shared ? Icons.person_rounded : Icons.group_rounded, size: 18),
                      label: Text(item.shared ? l.fridgeKeep : l.fridgeShare),
                      onPressed: () => _try(widget.cubit.shareFridgeItem(item.id, shared: !item.shared)),
                    ),
                    OutlinedButton.icon(
                      key: Key('fridge-remove-${item.id}'),
                      style: style,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(l.fridgeTakeOut),
                      onPressed: () => _try(widget.cubit.removeFridgeItem(item.id)),
                    ),
                  ] else
                    OutlinedButton.icon(
                      key: Key('fridge-used-${item.id}'),
                      style: style,
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: Text(l.fridgeUsedUp),
                      onPressed: () => _usedUp(item),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One item standing on its shelf: its drawing, its name and whose it is.
class _Slot extends StatelessWidget {
  const _Slot({
    super.key,
    required this.item,
    required this.owner,
    required this.chosen,
    required this.motion,
    required this.onTap,
  });

  final FridgeItem item;
  final String owner;
  final bool chosen;
  final bool motion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final who = item.mine ? l.fridgeYou : owner;
    final art = Stack(
      clipBehavior: Clip.none,
      children: [
        PixelArt(foodArt[foodFor(item.name)]!, size: 52),
        // Someone else's own: a lock on it.
        if (!item.mine && !item.shared)
          const PositionedDirectional(end: -6, bottom: 0, child: PixelArt(lockArt, size: 22)),
      ],
    );
    return _Reveal(
      child: Semantics(
        button: true,
        selected: chosen,
        child: InkWell(
          key: Key('fridge-item-${item.id}'),
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
            decoration: BoxDecoration(
              color: chosen ? const Color(0xFFFFF6D8) : null,
              border: Border.all(color: chosen ? _ink : const Color(0x00000000), width: 2),
            ),
            child: Column(
              children: [
                // The chosen one is lifted off the shelf.
                AnimatedSlide(
                  offset: Offset(0, chosen ? -0.12 : 0),
                  duration: motion ? const Duration(milliseconds: 180) : Duration.zero,
                  curve: Curves.easeOutBack,
                  child: art,
                ),
                Text(item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _ink)),
                Text(who,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: Color(0xFF43545F))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const lockArt = [
  '................',
  '.....kkkkkk.....',
  '....kssssssk....',
  '....ksk..ksk....',
  '....ksk..ksk....',
  '..kkkkkkkkkkkk..',
  '..kyyyyyyyyyyk..',
  '..kyyyyyyyyyYk..',
  '..kyyyykkyyyYk..',
  '..kyyyykkyyyYk..',
  '..kyyyyykyyyYk..',
  '..kyyyyykyyyYk..',
  '..kyYYYYYYYYYk..',
  '..kkkkkkkkkkkk..',
  '................',
  '................',
];

/// The lit inside of the fridge, framed in pixels.
class _Inside extends StatelessWidget {
  const _Inside({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: const _InsidePainter(),
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 20, 14, 18), child: child),
      );
}

class _InsidePainter extends CustomPainter {
  const _InsidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    void rect(int color, double x, double y, double w, double h) {
      paint.color = Color(color);
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint);
    }

    final w = size.width, h = size.height;
    // Outline with stepped corners, then the metal rim.
    rect(0xFF1C2B36, 4, 0, w - 8, h);
    rect(0xFF1C2B36, 0, 4, w, h - 8);
    rect(_frame.toARGB32(), 4, 4, w - 8, h - 8);
    rect(0xFFB9CBD6, 6, 6, w - 12, h - 12);
    rect(0xFFDDF1F8, 10, 10, w - 20, h - 20);
    // Darker at the sides, light from the lamp at the top.
    rect(0xFFC8E4F0, 10, 10, 4, h - 20);
    rect(0xFFC8E4F0, w - 14, 10, 4, h - 20);
    rect(0xFFFFF3B0, w / 2 - 22, 8, 44, 5);
    rect(0xFFF2FBFF, w / 2 - 34, 13, 68, 4);
    // Frost.
    final random = math.Random(11);
    for (var i = 0; i < (w * h / 2600).round(); i++) {
      final x = 16 + random.nextDouble() * math.max(0.0, w - 36);
      final y = 20 + random.nextDouble() * math.max(0.0, h - 40);
      rect(0xFFFFFFFF, x.roundToDouble(), y.roundToDouble(), 4, 4);
    }
  }

  @override
  bool shouldRepaint(_InsidePainter old) => false;
}

/// A glass shelf with its front edge.
class _Shelf extends StatelessWidget {
  const _Shelf();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Container(height: 3, color: const Color(0xFFFFFFFF)),
          Container(
              height: 6,
              decoration: const BoxDecoration(
                  color: Color(0xFF8FC3DA),
                  border: Border(bottom: BorderSide(color: _frame, width: 2)))),
          Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 6), color: const Color(0x33244E5F)),
        ],
      );
}

/// The two doors swinging open when the fridge is first shown.
class _Doors extends StatelessWidget {
  const _Doors({required this.motion, required this.child});

  final bool motion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!motion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 650),
      curve: const Interval(0.25, 1, curve: Curves.easeInOutCubic),
      child: child,
      builder: (context, closed, child) => Stack(
        children: [
          child!,
          if (closed > 0)
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _DoorPainter(closed))),
            ),
        ],
      ),
    );
  }
}

class _DoorPainter extends CustomPainter {
  _DoorPainter(this.closed);

  /// 1 while shut, 0 once open.
  final double closed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final width = size.width / 2 * closed;
    for (final left in [true, false]) {
      final x = left ? 0.0 : size.width - width;
      void rect(int color, double dx, double y, double w, double h) {
        paint.color = Color(color);
        canvas.drawRect(Rect.fromLTWH(dx, y, w, h), paint);
      }

      rect(0xFF1C2B36, x, 0, width, size.height);
      if (width < 12) continue;
      rect(0xFFC4D2DA, x + 4, 4, width - 8, size.height - 8);
      rect(0xFFE8F1F5, x + 8, 8, 4, size.height - 16);
      // The handle at the middle edge.
      rect(0xFF4D5C66, left ? x + width - 12 : x + 8, size.height / 2 - 28, 4, 56);
    }
  }

  @override
  bool shouldRepaint(_DoorPainter old) => old.closed != closed;
}

/// Slides something in when it first shows.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
        ),
        child: child,
      );
}
