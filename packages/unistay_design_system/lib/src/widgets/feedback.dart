import 'dart:async';

import 'package:flutter/material.dart';

import '../tokens/colors.dart';
import '../tokens/layout_sizes.dart';
import 'buttons.dart';
import 'motion.dart';

enum ToastType { success, error, info }

OverlayEntry? _currentToast;
Timer? _toastTimer;

/// Top banner toast from the prototype (blue success, dark info, red error). With [onTap] it can be
/// tapped while it shows (and stays a little longer); otherwise touches pass through it.
/// [actionLabel] names what a tap does ("Undo") in place of the arrow.
void showToast(BuildContext context, String message,
    [ToastType type = ToastType.success, VoidCallback? onTap, String? actionLabel]) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastTimer?.cancel();
  _currentToast?.remove();

  final color = switch (type) {
    ToastType.error => AppColors.rose600,
    ToastType.info => AppColors.slate800,
    ToastType.success => AppColors.primary,
  };
  late final OverlayEntry entry;
  void dismiss() {
    if (_currentToast != entry) return;
    _toastTimer?.cancel();
    entry.remove();
    _currentToast = null;
  }

  Widget touchable(Widget child) => onTap == null
      ? child
      : Semantics(
          button: true,
          child: GestureDetector(
            onTap: () {
              dismiss();
              onTap();
            },
            child: child,
          ),
        );
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: MediaQuery.of(ctx).padding.top + 16,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: onTap == null,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: FractionallySizedBox(
              widthFactor: 0.9,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: motionDuration(ctx, const Duration(milliseconds: 220)),
                builder: (_, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset(0, (1 - v) * -12), child: child),
                ),
                child: touchable(Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 16, offset: const Offset(0, 6)),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, size: 16, color: Colors.white),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            message,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (onTap != null && actionLabel != null) ...[
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              actionLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.underline,
                                decorationColor: Colors.white,
                              ),
                            ),
                          ),
                        ] else if (onTap != null)
                          // Mirrors itself in right-to-left layouts.
                          const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white),
                      ],
                    ),
                  ),
                )),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _currentToast = entry;
  overlay.insert(entry);
  _toastTimer = Timer(Duration(milliseconds: onTap == null ? 3200 : 5000), dismiss);
}

/// Custom confirmation modal (Cancel / Confirm). Resolves to `true` on confirm.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) {
      final p = ctx.palette;
      return Dialog(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          // Scrolls where a long question or large text does not fit.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary)),
                const SizedBox(height: 12),
                Text(message, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _DialogButton(
                        label: MaterialLocalizations.of(ctx).cancelButtonLabel,
                        background: p.chip,
                        foreground: p.textBody,
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DialogButton(
                        label: confirmLabel,
                        background: danger ? AppColors.rose600 : AppColors.primary,
                        foreground: Colors.white,
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({required this.label, required this.background, required this.foreground, required this.onTap});
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppLayout.minTouchTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Center(
                  heightFactor: 1,
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: foreground, fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Modal card that slides up from the bottom (report listing, write review,
/// reschedule). [builder] receives the sheet's context for `Navigator.pop`.
Future<T?> showModalCard<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) {
        final p = ctx.palette;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 390),
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(title,
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary)),
                          ),
                          CircleIconBtn(
                            icon: Icons.close_rounded,
                            iconSize: 24,
                            foreground: p.textSecondary,
                            tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Bounded, so a tall form scrolls (with the keyboard open, say) instead of overflowing.
                      Flexible(child: builder(ctx)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
