// "Someone took my food": the button, the alarm that sounds, and the game that looks for the
// imposter. The server keeps the rules (functions/lib/alarm-case.js).

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../home_game/home_art.dart';
import '../home_game/pixel_food.dart';
import '../state/roommate_cubit.dart';

const _ink = Color(0xFF2B1210);
const _red = Color(0xFFD32F2F);

/// Each member's drawing, the same as in the picture of the home.
Map<String, Look> looksOf(RoommateHome home) {
  final ids = [for (final m in home.members) m.id]..sort();
  return {for (var i = 0; i < ids.length; i++) ids[i]: looks[i % looks.length]};
}

String _nameOf(RoommateHome home, String id, AppLocalizations l) =>
    home.members.where((m) => m.id == id).firstOrNull?.name ?? l.alarmSomeone;

/// What the alarm says happened.
String alarmHeadline(RoommateHome home, FridgeAlarm alarm, AppLocalizations l) =>
    alarm.mine ? l.alarmSaysMine(alarm.item) : l.alarmSays(_nameOf(home, alarm.reporterId, l), alarm.item);

/// How a closed case ended, in a line.
String alarmVerdict(RoommateHome home, FridgeAlarm alarm, AppLocalizations l) {
  final me = home.members.where((m) => m.me).firstOrNull?.id;
  final culprit = alarm.culpritId;
  if (culprit.isEmpty) return l.alarmUnsolved;
  if (alarm.outcome == AlarmOutcome.confessed) {
    return culprit == me ? l.alarmYouConfessed : l.alarmConfessed(_nameOf(home, culprit, l));
  }
  return culprit == me ? l.alarmSuspectYou : l.alarmSuspect(_nameOf(home, culprit, l));
}

/// A red button with a pixel edge and a siren on it.
class AlarmButton extends StatelessWidget {
  const AlarmButton({super.key, required this.onPressed});

  /// Null where there is nobody to alarm.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final on = onPressed != null;
    return Semantics(
      button: true,
      enabled: on,
      child: Material(
        color: on ? _red : const Color(0xFF8A7A78),
        child: InkWell(
          key: const Key('raise-alarm'),
          onTap: onPressed,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x66FFFFFF), width: 4),
                left: BorderSide(color: Color(0x66FFFFFF), width: 4),
                right: BorderSide(color: Color(0x66000000), width: 4),
                bottom: BorderSide(color: Color(0x80000000), width: 6),
              ),
            ),
            child: Row(
              children: [
                const PixelArt(sirenArt, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.alarmButton,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                      Text(on ? l.alarmButtonHint : l.alarmAlone,
                          style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks what went missing, then sounds the alarm. [beforeSounding] closes what the alarm should
/// not sound over.
Future<void> raiseAlarm(BuildContext context, RoommateCubit cubit, {VoidCallback? beforeSounding}) async {
  final item = await showModalCard<String>(
    context,
    title: context.l10n.alarmWhatMissing,
    builder: (_) => _WhatMissing(cubit: cubit),
  );
  if (item == null || !context.mounted) return;
  // Still there once the sheet this was asked from has closed.
  final screen = Navigator.of(context, rootNavigator: true).context;
  final l = context.l10n;
  beforeSounding?.call();
  final result = await cubit.raiseAlarm(item);
  if (!screen.mounted || result == RaiseResult.raised) return;
  showToast(screen, result == RaiseResult.tooSoon ? l.alarmTooSoon : l.alarmFailed, ToastType.error);
}

class _WhatMissing extends StatefulWidget {
  const _WhatMissing({required this.cubit});

  final RoommateCubit cubit;

  @override
  State<_WhatMissing> createState() => _WhatMissingState();
}

class _WhatMissingState extends State<_WhatMissing> {
  final _item = TextEditingController();

  @override
  void dispose() {
    _item.dispose();
    super.dispose();
  }

  void _send() {
    final item = _item.text.trim();
    if (item.isNotEmpty) Navigator.of(context).pop(item);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    // Mine and those for everyone: what can go missing from me.
    final mine = {
      for (final i in widget.cubit.state.home?.fridge ?? const <FridgeItem>[])
        if (i.mine || i.shared) i.name,
    };
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mine.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in mine)
                  ChoiceChip(
                    avatar: PixelArt(foodArt[foodFor(name)]!, size: 20),
                    label: Text(name),
                    showCheckmark: false,
                    selected: _item.text == name,
                    onSelected: (_) => setState(() => _item.text = name),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('alarm-item'),
            controller: _item,
            maxLength: FridgeItem.longestName,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              hintText: l.alarmItemHint,
              counterText: '',
              filled: true,
              fillColor: p.surfaceMuted,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('alarm-send'),
            onPressed: _item.text.trim().isEmpty ? null : _send,
            style: FilledButton.styleFrom(
                backgroundColor: _red, foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
            icon: const Icon(Icons.notifications_active_rounded),
            label: Text(l.alarmRaise),
          ),
        ],
      ),
    );
  }
}

/// Sounds each new alarm once over whatever tab is open, to everyone in its game who has not
/// answered it.
class AlarmGate extends StatefulWidget {
  const AlarmGate({super.key, required this.child});

  final Widget child;

  @override
  State<AlarmGate> createState() => _AlarmGateState();
}

class _AlarmGateState extends State<AlarmGate> {
  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<RoommateCubit?>();
    final alarm = cubit?.state.home?.alarm;
    if (cubit != null && alarm != null && alarm.open && !alarm.iAnswered && !cubit.announced.contains(alarm.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && cubit.announced.add(alarm.id)) unawaited(_sound(cubit));
      });
    }
    return widget.child;
  }

  Future<void> _sound(RoommateCubit cubit) async {
    final find = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0x00000000),
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, __, ___) => _AlarmScreen(cubit: cubit),
    );
    if (find == true && mounted) await openCase(context, cubit);
  }
}

/// The whole screen flashing red, with the siren. It flashes slowly, for five seconds, and not at
/// all with reduced motion.
class _AlarmScreen extends StatefulWidget {
  const _AlarmScreen({required this.cubit});

  final RoommateCubit cubit;

  @override
  State<_AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<_AlarmScreen> with SingleTickerProviderStateMixin {
  static const _flashes = 5;
  late final _flash = AnimationController(vsync: this, duration: const Duration(seconds: _flashes));
  final _buzzes = <Timer>[];

  @override
  void initState() {
    super.initState();
    // The phone buzzes three times, with the alert sound where the platform has one.
    for (var i = 0; i < 3; i++) {
      _buzzes.add(Timer(Duration(milliseconds: 600 * i), () {
        unawaited(HapticFeedback.vibrate());
        unawaited(SystemSound.play(SystemSoundType.alert));
      }));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && _flash.status == AnimationStatus.dismissed) _flash.forward();
  }

  @override
  void dispose() {
    for (final buzz in _buzzes) {
      buzz.cancel();
    }
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return BlocBuilder<RoommateCubit, RoommateState>(
      bloc: widget.cubit,
      builder: (context, state) {
        final home = state.home;
        final alarm = home?.alarm;
        return AnimatedBuilder(
          animation: _flash,
          builder: (context, child) {
            // One slow flash a second, ending steady.
            final wave = math.sin(_flash.value * _flashes * math.pi).abs();
            return Material(color: Color.lerp(const Color(0xFF580A0A), const Color(0xFFC62828), wave), child: child);
          },
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  key: const Key('alarm-screen'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _flash,
                      builder: (context, child) => Transform.scale(
                          scale: 1 + 0.12 * math.sin(_flash.value * _flashes * math.pi).abs(), child: child),
                      child: const PixelArt(sirenArt, size: 160),
                    ),
                    const SizedBox(height: 12),
                    Text(l.alarmShout,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            color: Color(0xFFFFE066),
                            shadows: [Shadow(color: _ink, offset: Offset(4, 4))])),
                    const SizedBox(height: 12),
                    if (home != null && alarm != null) ...[
                      PixelArt(foodArt[foodFor(alarm.item)]!, size: 72),
                      const SizedBox(height: 8),
                      Text(alarmHeadline(home, alarm, l),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('alarm-find'),
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _ink,
                          shape: const RoundedRectangleBorder(side: BorderSide(color: _ink, width: 3)),
                          minimumSize: const Size(220, 52)),
                      child: Text(l.alarmFind, style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('alarm-later'),
                      onPressed: () => Navigator.of(context).pop(false),
                      style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(120, 48)),
                      child: Text(l.alarmLater),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens the game of the alarm that is on, or its result.
Future<void> openCase(BuildContext context, RoommateCubit cubit) {
  final alarm = cubit.state.home?.alarm;
  if (alarm == null) return Future.value();
  cubit.refresh();
  return showModalCard<void>(
    context,
    title: context.l10n.alarmCaseTitle(alarm.item),
    builder: (_) => CaseSheet(cubit: cubit),
  );
}

class CaseSheet extends StatefulWidget {
  const CaseSheet({super.key, required this.cubit});

  final RoommateCubit cubit;

  @override
  State<CaseSheet> createState() => _CaseSheetState();
}

class _CaseSheetState extends State<CaseSheet> {
  String? _suspect;
  bool _sending = false;

  Future<void> _try(Future<bool> Function() step) async {
    if (_sending) return;
    setState(() => _sending = true);
    final saved = await step();
    if (!mounted) return;
    setState(() => _sending = false);
    if (!saved) showToast(context, context.l10n.alarmFailed, ToastType.error);
  }

  Future<void> _confess(FridgeAlarm alarm) async {
    final l = context.l10n;
    final sure = await showConfirmDialog(
      context,
      title: l.alarmConfessTitle,
      message: l.alarmConfessBody(alarm.item),
      confirmLabel: l.alarmConfess,
    );
    if (sure && mounted) await _try(() => widget.cubit.confessToAlarm(alarm.id));
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<RoommateCubit, RoommateState>(
        bloc: widget.cubit,
        builder: (context, state) {
          final home = state.home;
          final alarm = home?.alarm;
          if (home == null || alarm == null) return const SizedBox.shrink();
          return SingleChildScrollView(
            child: alarm.open ? _game(context, home, alarm) : _result(context, home, alarm),
          );
        },
      );

  Widget _game(BuildContext context, RoommateHome home, FridgeAlarm alarm) {
    final l = context.l10n;
    final p = context.palette;
    final looks = looksOf(home);
    final me = home.members.where((m) => m.me).firstOrNull?.id;
    final suspects = [
      for (final id in alarm.players)
        if (id != me && id != alarm.reporterId) id,
    ];
    final quiet = TextStyle(fontSize: 13, color: p.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(alarmHeadline(home, alarm, l),
            textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
        const SizedBox(height: 12),
        if (!alarm.iAnswered) ...[
          if (suspects.isNotEmpty) ...[
            Text(l.alarmPickSuspect, textAlign: TextAlign.center, style: quiet),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final id in suspects)
                  _Suspect(
                    key: Key('suspect-$id'),
                    name: _nameOf(home, id, l),
                    look: looks[id],
                    chosen: _suspect == id,
                    onTap: () => setState(() => _suspect = id),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('alarm-vote'),
              onPressed: _sending || !suspects.contains(_suspect)
                  ? null
                  : () => _try(() => widget.cubit.voteOnAlarm(alarm.id, _suspect!)),
              style: FilledButton.styleFrom(
                  backgroundColor: _red, foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
              child: Text(l.alarmVote),
            ),
          ],
          TextButton(
            key: const Key('alarm-no-idea'),
            onPressed: _sending ? null : () => _try(() => widget.cubit.voteOnAlarm(alarm.id, '')),
            style: TextButton.styleFrom(foregroundColor: p.primaryText, minimumSize: const Size(48, 48)),
            child: Text(l.alarmNoIdea),
          ),
        ] else ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final id in alarm.players)
                _Suspect(
                  name: _nameOf(home, id, l),
                  look: looks[id],
                  answered: alarm.answered.contains(id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(l.alarmWaiting,
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
        ],
        const SizedBox(height: 4),
        Text(l.alarmAnswered(alarm.answered.length, alarm.players.length), textAlign: TextAlign.center, style: quiet),
        const SizedBox(height: 8),
        if (!alarm.mine)
          OutlinedButton(
            key: const Key('alarm-confess'),
            onPressed: _sending ? null : () => _confess(alarm),
            style: OutlinedButton.styleFrom(foregroundColor: p.textPrimary, minimumSize: const Size(48, 48)),
            child: Text(l.alarmConfess),
          )
        else
          OutlinedButton(
            key: const Key('alarm-call-off'),
            onPressed: _sending
                ? null
                : () async {
                    final navigator = Navigator.of(context);
                    await _try(() => widget.cubit.callOffAlarm(alarm.id));
                    if (mounted && widget.cubit.state.home?.alarm == null) navigator.pop();
                  },
            style: OutlinedButton.styleFrom(foregroundColor: p.textPrimary, minimumSize: const Size(48, 48)),
            child: Text(l.alarmCallOff),
          ),
      ],
    );
  }

  Widget _result(BuildContext context, RoommateHome home, FridgeAlarm alarm) {
    final l = context.l10n;
    final p = context.palette;
    final found = alarm.culpritId.isNotEmpty;
    final motion = !MediaQuery.disableAnimationsOf(context);
    return Column(
      key: const Key('alarm-result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: TweenAnimationBuilder<double>(
            key: ValueKey(alarm.id),
            tween: Tween(begin: 0, end: 1),
            duration: motion ? const Duration(milliseconds: 900) : Duration.zero,
            curve: Curves.elasticOut,
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: found
                ? Column(
                    children: [
                      PixelCharacter(look: looksOf(home)[alarm.culpritId] ?? looks.first, size: 128),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: _red, border: Border.all(color: _ink, width: 3)),
                        child: Text(l.alarmImposter,
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2, color: Colors.white)),
                      ),
                    ],
                  )
                : PixelArt(foodArt[foodFor(alarm.item)]!, size: 96),
          ),
        ),
        const SizedBox(height: 12),
        Text(alarmVerdict(home, alarm, l),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.textPrimary)),
        const SizedBox(height: 4),
        if (alarm.outcome == AlarmOutcome.suspect) ...[
          Text(l.alarmVotes(alarm.count, alarm.voted),
              textAlign: TextAlign.center, style: TextStyle(color: p.textSecondary)),
          Text(l.alarmGuess, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.textSecondary)),
        ] else if (!found)
          Text(l.alarmUnsolvedBody, textAlign: TextAlign.center, style: TextStyle(color: p.textSecondary)),
      ],
    );
  }
}

/// A player's drawing on a tile with their name.
class _Suspect extends StatelessWidget {
  const _Suspect({super.key, required this.name, required this.look, this.chosen = false, this.answered, this.onTap});

  final String name;
  final Look? look;
  final bool chosen;

  /// While waiting: whether they have answered.
  final bool? answered;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: onTap != null,
      selected: chosen,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 96,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: chosen ? const Color(0x33D32F2F) : p.surfaceMuted,
            border: Border.all(color: chosen ? _red : p.borderStrong, width: chosen ? 3 : 2),
          ),
          child: Column(
            children: [
              PixelCharacter(look: look ?? looks.first, size: 64),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.textPrimary)),
              if (answered != null)
                Icon(answered! ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded,
                    size: 18, color: answered! ? const Color(0xFF2E7D32) : p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// A member's drawing on its own.
class PixelCharacter extends StatelessWidget {
  const PixelCharacter({super.key, required this.look, required this.size});

  final Look look;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _CharacterPainter(look));
}

class _CharacterPainter extends CustomPainter {
  _CharacterPainter(this.look);
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    // A character is drawn about 22 art pixels square, its feet near the bottom.
    canvas.scale(size.width / 24);
    paintCharacter(canvas, const Offset(12, 15), look);
  }

  @override
  bool shouldRepaint(_CharacterPainter old) => old.look != look;
}
