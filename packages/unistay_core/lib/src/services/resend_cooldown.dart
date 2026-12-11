import 'dart:async';

import 'package:flutter/widgets.dart';

/// How long an account waits before another verification email can be asked for. Kept in memory, per
/// account, so that leaving a screen does not end the wait.
class ResendCooldown extends ChangeNotifier {
  ResendCooldown({this.duration = const Duration(seconds: 60), DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final Duration duration;
  final DateTime Function() _clock;
  final _sentAt = <String, ({DateTime at, Duration wait})>{};

  /// An email has just been sent to [uid]'s address. The next may be asked for after [wait], or
  /// after [duration] without one.
  void start(String uid, [Duration? wait]) {
    _sentAt[uid] = (at: _clock(), wait: wait ?? duration);
    notifyListeners();
  }

  /// Ends [uid]'s wait: nothing was sent after all.
  void clear(String uid) {
    if (_sentAt.remove(uid) != null) notifyListeners();
  }

  /// The whole seconds [uid] still has to wait; 0 when an email may be asked for.
  int secondsLeft(String uid) {
    final sent = _sentAt[uid];
    if (sent == null) return 0;
    final left = sent.wait - _clock().difference(sent.at);
    // Rounded up, so that the wait never shows 0 before it is over. A clock set back cannot
    // lengthen it.
    return left <= Duration.zero
        ? 0
        : (left > sent.wait ? sent.wait.inSeconds : (left.inMilliseconds / 1000).ceil());
  }
}

/// Builds with the seconds [uid] still has to wait, counting down each second.
class CooldownBuilder extends StatefulWidget {
  const CooldownBuilder({super.key, required this.cooldown, required this.uid, required this.builder});

  final ResendCooldown cooldown;
  final String uid;
  final Widget Function(BuildContext context, int secondsLeft) builder;

  @override
  State<CooldownBuilder> createState() => _CooldownBuilderState();
}

class _CooldownBuilderState extends State<CooldownBuilder> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.cooldown.addListener(_changed);
    _schedule();
  }

  @override
  void didUpdateWidget(covariant CooldownBuilder old) {
    super.didUpdateWidget(old);
    if (old.cooldown != widget.cooldown) {
      old.cooldown.removeListener(_changed);
      widget.cooldown.addListener(_changed);
    }
    _schedule();
  }

  void _changed() {
    _schedule();
    if (mounted) setState(() {});
  }

  /// Ticks only while there is something to count.
  void _schedule() {
    if (widget.cooldown.secondsLeft(widget.uid) == 0) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _changed());
    }
  }

  @override
  void dispose() {
    widget.cooldown.removeListener(_changed);
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.cooldown.secondsLeft(widget.uid));
}
