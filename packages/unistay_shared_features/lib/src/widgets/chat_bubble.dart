import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Brings in a message that has just appeared in an open conversation: it fades in as it rises into
/// place. It is simply there when [arrives] is false, or when reduced motion is asked for.
class ArrivingMessage extends StatefulWidget {
  const ArrivingMessage({super.key, required this.arrives, required this.child});

  /// Read when the widget first appears only.
  final bool arrives;
  final Widget child;

  static const duration = Duration(milliseconds: 220);

  @override
  State<ArrivingMessage> createState() => _ArrivingMessageState();
}

class _ArrivingMessageState extends State<ArrivingMessage> with SingleTickerProviderStateMixin {
  /// Null for a message that did not animate in.
  AnimationController? _controller;
  CurvedAnimation? _curve;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller?.value = 1;
    } else if (!_started && widget.arrives) {
      final controller = _controller = AnimationController(vsync: this, duration: ArrivingMessage.duration);
      _curve = CurvedAnimation(parent: controller, curve: Curves.easeOut);
      controller.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _curve?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = _curve;
    if (curve == null) return widget.child;
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(curve),
        child: widget.child,
      ),
    );
  }
}

/// One message of a conversation: the bubble with its time and, on the reader's own messages, how
/// far it got. A failed message says why and offers another try; a received one that asks for money
/// carries a warning.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.endsGroup,
    required this.onLongPress,
    this.failure,
    this.onRetry,
    this.onDiscard,
  });

  final ChatMessage message;
  final bool mine;

  /// The last of a run of messages from one sender: it gets the pointed corner.
  final bool endsGroup;
  final VoidCallback onLongPress;

  /// Why sending failed; null for any other message.
  final Object? failure;

  /// Null when another try is not possible.
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // With the rail beside it, a wide window leaves the chat less than its whole width.
    final width = math.min(MediaQuery.sizeOf(context).width * 0.78, 560).toDouble();
    final tail = Radius.circular(endsGroup ? 4 : 16);
    final failed = failure;

    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            constraints: BoxConstraints(maxWidth: width),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: mine ? AppColors.primary : p.surface,
              border: mine ? null : Border.all(color: p.border),
              borderRadius: BorderRadiusDirectional.only(
                topStart: const Radius.circular(16),
                topEnd: const Radius.circular(16),
                bottomStart: mine ? const Radius.circular(16) : tail,
                bottomEnd: mine ? tail : const Radius.circular(16),
              ),
            ),
            // As wide as the text, or as the time line under a very short one.
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UserText(
                    message.text,
                    style: TextStyle(fontSize: 15, height: 1.4, color: mine ? Colors.white : p.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        timeText(l, message.createdAt),
                        style: TextStyle(fontSize: 12, color: mine ? Colors.white : p.textMuted),
                      ),
                      if (mine) ...[const SizedBox(width: 4), _tick(l)],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (failed != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: _Failed(failure: failed, onRetry: onRetry, onDiscard: onDiscard),
          ),
        if (!mine && asksForCashOrDeposit(message.text))
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: const _MoneyWarning(),
          ),
      ],
    );
  }

  /// A clock while sending, one check once sent, two once read.
  Widget _tick(AppLocalizations l) {
    final (icon, label) = failure != null
        ? (Icons.error_outline_rounded, null)
        : message.pending
            ? (Icons.schedule_rounded, l.chatSending)
            : message.read
                ? (Icons.done_all_rounded, l.chatReadTick)
                : (Icons.check_rounded, l.chatSentTick);
    return Icon(icon,
        size: 14, semanticLabel: label, color: message.read && !message.pending ? Colors.white : AppColors.blue200);
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.failure, required this.onRetry, required this.onDiscard});

  final Object failure;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final color = context.isDark ? AppColors.rose400 : AppColors.rose700;
    final f = failure;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              f is AppFailure ? failureText(l, f) : l.chatSendFailed,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 14, height: 1.4, color: color),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              if (onRetry != null)
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(l.commonRetry),
                ),
              if (onDiscard != null)
                TextButton(
                  onPressed: onDiscard,
                  style: TextButton.styleFrom(foregroundColor: color),
                  child: Text(l.commonDelete),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoneyWarning extends StatelessWidget {
  const _MoneyWarning();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded,
              size: 14, color: context.isDark ? AppColors.amber400 : AppColors.amber700),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              context.l10n.chatMoneyWarning,
              style: TextStyle(fontSize: 14, height: 1.4, color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
