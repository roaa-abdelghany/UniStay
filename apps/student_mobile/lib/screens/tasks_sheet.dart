// The home's task board in pixel art: paper notes pinned to cork, each roommate's points above them.
// The server keeps the rules (functions/lib/chore-board.js).

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../home_game/home_art.dart';
import '../home_game/pixel_food.dart';
import '../home_game/pixel_tasks.dart';
import '../state/roommate_cubit.dart';
import 'alarm_screens.dart';

// The notes are paper, in dark mode too.
const _ink = Color(0xFF3A2416);
const _faint = Color(0xFF6B5442);

/// Opens the task board over the home.
Future<void> openTasks(BuildContext context) {
  final cubit = context.read<RoommateCubit>();
  cubit.refresh();
  return showModalCard<void>(
    context,
    title: context.l10n.tasksTitle,
    builder: (_) => TasksSheet(cubit: cubit),
  );
}

/// The way into the board from the home.
class TasksCard extends StatelessWidget {
  const TasksCard({super.key, required this.board, required this.onTap});

  final ChoreBoard board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final open = board.tasks.where((t) => t.status == ChoreStatus.open).length;
    final check = board.tasks.where((t) => t.waitsForMe).length;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.border)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const Key('open-tasks'),
        onTap: onTap,
        leading: const PixelArt(pinArt, size: 28),
        title: Text(l.tasksTitle, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
        subtitle: Text(l.tasksSummary(open, check),
            style: TextStyle(color: check > 0 ? p.primaryText : p.textSecondary)),
        trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
      ),
    );
  }
}

class TasksSheet extends StatefulWidget {
  const TasksSheet({super.key, required this.cubit});

  final RoommateCubit cubit;

  @override
  State<TasksSheet> createState() => _TasksSheetState();
}

class _TasksSheetState extends State<TasksSheet> {
  final _name = TextEditingController();
  final _form = GlobalKey();
  int _effort = 1;
  bool _writing = false;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// One change at a time, so that a second tap does nothing.
  Future<bool> _try(Future<bool> Function() change) async {
    if (_sending) return false;
    setState(() => _sending = true);
    final saved = await change();
    if (!mounted) return saved;
    setState(() => _sending = false);
    if (!saved) showToast(context, context.l10n.tasksFailed, ToastType.error);
    return saved;
  }

  /// Shows the form for a new task and brings its top into view.
  void _write() {
    setState(() => _writing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final form = _form.currentContext;
      if (form == null) return;
      Scrollable.ensureVisible(form,
          duration: MediaQuery.disableAnimationsOf(form) ? Duration.zero : const Duration(milliseconds: 250));
    });
  }

  Future<void> _pin() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    if (await _try(() => widget.cubit.addChore(name, effort: _effort)) && mounted) {
      setState(() {
        _name.clear();
        _effort = 1;
        _writing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<RoommateCubit, RoommateState>(
        bloc: widget.cubit,
        builder: (_, state) {
          final home = state.home;
          if (home == null) return const SizedBox.shrink();
          final l = context.l10n;
          final p = context.palette;
          final board = home.chores;
          final names = {for (final m in home.members) m.id: m.name};
          String who(String id) => names[id] ?? l.alarmSomeone;
          final motion = !MediaQuery.disableAnimationsOf(context);
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Scores(home: home),
                const SizedBox(height: 12),
                _Cork(
                  child: AnimatedSize(
                    duration: motion ? const Duration(milliseconds: 220) : Duration.zero,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (board.tasks.isEmpty)
                          _Note(
                            tint: 0,
                            motion: motion,
                            child: Text(l.tasksEmpty,
                                textAlign: TextAlign.center, style: const TextStyle(color: _ink)),
                          ),
                        for (final task in board.tasks)
                          _Note(
                            key: ValueKey(task.id),
                            tint: task.status.index,
                            motion: motion,
                            child: _task(context, task, who(task.whoId)),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_writing)
                  _composer(context)
                else
                  FilledButton.icon(
                    key: const Key('task-new'),
                    onPressed: _write,
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(l.tasksNew),
                  ),
                if (board.done.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l.tasksLately, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                  const SizedBox(height: 4),
                  for (final d in board.done)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          PixelArt(taskArt[taskFor(d.name)]!, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(l.tasksDoneBy(d.name, who(d.whoId), d.points),
                                style: TextStyle(fontSize: 13, color: p.textSecondary)),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Text(l.tasksLimit, style: TextStyle(fontSize: 12, color: p.textSecondary)),
              ],
            ),
          );
        },
      );

  /// What a note says, and what may be done with its task.
  Widget _task(BuildContext context, Chore task, String name) {
    final l = context.l10n;
    final says = switch (task.status) {
      ChoreStatus.open => null,
      ChoreStatus.taken => task.mine ? l.tasksYours : l.tasksTakenBy(name),
      ChoreStatus.checking => task.mine
          ? l.tasksChecking
          : (task.myVote == null ? l.tasksCheck(name) : l.tasksVoted),
    };
    Widget button(String key, String label, VoidCallback onPressed, {bool main = false}) => OutlinedButton(
          key: Key('task-$key-${task.id}'),
          onPressed: _sending ? null : onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: main ? Colors.white : _ink,
            backgroundColor: main ? const Color(0xFF2E7D4F) : Colors.white,
            side: const BorderSide(color: _ink, width: 2),
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size(48, 40),
          ),
          child: Text(label),
        );
    void step(ChoreStep step) => _try(() => widget.cubit.stepChore(task.id, step));
    void vote(bool ok) => _try(() => widget.cubit.voteOnChore(task.id, ok: ok));
    final actions = [
      if (task.status == ChoreStatus.open) ...[
        button('take', l.tasksTake, () => step(ChoreStep.take), main: true),
        if (task.byMe) button('remove', l.tasksRemove, () => step(ChoreStep.remove)),
      ],
      if (task.status == ChoreStatus.taken && task.mine) ...[
        button('done', l.tasksDone, () => step(ChoreStep.done), main: true),
        button('drop', l.tasksDrop, () => step(ChoreStep.drop)),
      ],
      if (task.waitsForMe) ...[
        button('yes', l.tasksYes, () => vote(true), main: true),
        button('no', l.tasksNo, () => vote(false)),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PixelArt(taskArt[taskFor(task.name)]!, size: 40),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.name, style: const TextStyle(fontWeight: FontWeight.w800, color: _ink)),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 2,
                    children: [
                      for (var i = 0; i < task.effort; i++) const PixelArt(starArt, size: 14),
                      Text(' ${l.tasksPoints(task.points)}',
                          style: const TextStyle(fontSize: 12, color: _faint)),
                    ],
                  ),
                  if (says != null) Text(says, style: const TextStyle(fontSize: 13, color: _ink)),
                  if (task.status == ChoreStatus.checking)
                    Text(l.tasksCount(task.yes, task.need), style: const TextStyle(fontSize: 12, color: _faint)),
                  if (task.refused && task.mine)
                    Text(l.tasksRefused, style: const TextStyle(fontSize: 12, color: Color(0xFF9E2F2A))),
                ],
              ),
            ),
          ],
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ],
    );
  }

  Widget _composer(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final efforts = [l.tasksEasy, l.tasksMedium, l.tasksHard];
    return Column(
      key: _form,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in [l.tasksDishes, l.tasksTrash, l.tasksBathroom, l.tasksFloor, l.tasksWater])
              ActionChip(
                avatar: PixelArt(taskArt[taskFor(name)]!, size: 20),
                label: Text(name),
                onPressed: () => setState(() => _name.text = name),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('task-name'),
          controller: _name,
          maxLength: Chore.longestName,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _pin(),
          decoration: InputDecoration(
            hintText: l.tasksNameHint,
            counterText: '',
            filled: true,
            fillColor: p.surfaceMuted,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < efforts.length; i++)
              ChoiceChip(
                key: Key('task-effort-${i + 1}'),
                label: Text('${efforts[i]} · ${l.tasksPoints(Chore.pointsOf[i + 1]!)}'),
                selected: _effort == i + 1,
                onSelected: (_) => setState(() => _effort = i + 1),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('task-pin'),
          onPressed: _sending || _name.text.trim().isEmpty ? null : _pin,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          child: Text(l.tasksPin),
        ),
      ],
    );
  }
}

/// Everyone's points, the leader under a crown.
class _Scores extends StatelessWidget {
  const _Scores({required this.home});

  final RoommateHome home;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final byId = looksOf(home);
    final names = {for (final m in home.members) m.id: m.name};
    final top = home.chores.scores.fold(0, (most, s) => math.max(most, s.points));
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final score in home.chores.scores)
          if (names[score.id] case final name?)
            Container(
              width: 80,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: p.surfaceMuted, border: Border.all(color: p.borderStrong, width: 2)),
              child: Column(
                children: [
                  SizedBox(
                    height: 18,
                    child: top > 0 && score.points == top ? const PixelArt(crownArt, size: 22) : null,
                  ),
                  PixelCharacter(look: byId[score.id] ?? looks.first, size: 40),
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  Text(l.tasksPoints(score.points),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: p.primaryText, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
      ],
    );
  }
}

/// The cork in its wooden frame.
class _Cork extends StatelessWidget {
  const _Cork({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: const _CorkPainter(),
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: child),
      );
}

class _CorkPainter extends CustomPainter {
  const _CorkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    void rect(int color, double x, double y, double w, double h) {
      paint.color = Color(color);
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint);
    }

    final w = size.width, h = size.height;
    rect(0xFF2B1A12, 0, 0, w, h);
    rect(0xFF8A5A34, 3, 3, w - 6, h - 6);
    rect(0xFFA9764A, 3, 3, w - 6, 3);
    rect(0xFF5E3C22, 8, 8, w - 16, h - 16);
    rect(0xFFC99B62, 10, 10, w - 20, h - 20);
    final random = math.Random(5);
    for (var i = 0; i < (w * h / 500).round(); i++) {
      final x = 12 + random.nextDouble() * math.max(0.0, w - 28);
      final y = 12 + random.nextDouble() * math.max(0.0, h - 28);
      rect(random.nextBool() ? 0xFFB5864F : 0xFFDAB07A, x.roundToDouble(), y.roundToDouble(), 4, 3);
    }
  }

  @override
  bool shouldRepaint(_CorkPainter old) => false;
}

/// A paper note held by a pin; its colour says where its task stands.
class _Note extends StatelessWidget {
  const _Note({super.key, required this.tint, required this.motion, required this.child});

  final int tint;
  final bool motion;
  final Widget child;

  static const _papers = [Color(0xFFFFF3A8), Color(0xFFD2ECFF), Color(0xFFFFD9E4)];

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motion ? const Duration(milliseconds: 300) : Duration.zero,
        curve: Curves.easeOutBack,
        builder: (context, t, child) => Transform.scale(scale: 0.85 + 0.15 * t, child: child),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
              decoration: BoxDecoration(
                color: _papers[tint % _papers.length],
                border: Border.all(color: _ink, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x55000000), offset: Offset(4, 4))],
              ),
              child: child,
            ),
            const Positioned(top: -8, child: PixelArt(pinArt, size: 22)),
          ],
        ),
      );
}
