import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens/colors.dart';
import '../tokens/layout_sizes.dart';
import 'tap_target.dart';

/// Full-width filled brand button (py-3.5, rounded-xl, blue shadow).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.color = AppColors.primary,
    this.expand = true,
    this.height = 52,
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final Color color;
  final bool expand;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final child = loading
        ? const SizedBox(
            width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 20, color: Colors.white), const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  // A second line where large text needs one.
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: fontSize),
                ),
              ),
            ],
          );
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || loading ? 1 : 0.45,
        child: Container(
          width: expand ? double.infinity : null,
          // As tall as asked, taller where large text needs it, and never too small to touch.
          constraints: BoxConstraints(minHeight: math.max(height, AppLayout.minTouchTarget)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              if (color == AppColors.primary)
                BoxShadow(color: AppColors.primary.withValues(alpha: 0.2), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: Material(
            color: color,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: enabled ? onPressed : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(height, AppLayout.minTouchTarget)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Center(widthFactor: expand ? null : 1, heightFactor: 1, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined brand button (border-[#1D6FE0], text blue).
class OutlineBrandButton extends StatelessWidget {
  const OutlineBrandButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = 52,
    this.borderWidth = 1,
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double borderWidth;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = p.primaryText;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: SizedBox(
          width: double.infinity,
          child: Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: c, width: borderWidth),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              hoverColor: p.primarySoft,
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(height, AppLayout.minTouchTarget)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Center(
                    heightFactor: 1,
                    child: Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: fontSize)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact pill/rounded button used inside cards (e.g. "Edit", "Accept").
class SmallButton extends StatelessWidget {
  const SmallButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.background,
    required this.foreground,
    this.border,
    this.icon,
    this.expand = false,
    this.radius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    this.fontSize = 14,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;
  final Color? border;
  final IconData? icon;
  final bool expand;
  final double radius;
  final EdgeInsets padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: border == null ? BorderSide.none : BorderSide(color: border!),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onPressed,
        child: Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 14, color: foreground), const SizedBox(width: 6)],
              // Wraps instead of overflowing where the button is narrower than its label.
              Flexible(
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: foreground, fontWeight: FontWeight.w700, fontSize: fontSize)),
              ),
            ],
          ),
        ),
      ),
    );
    final target = Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      child: MinTapTarget(child: btn),
    );
    return expand ? SizedBox(width: double.infinity, child: target) : target;
  }
}

/// Round icon button (back button, overlay buttons on photos, header actions).
class CircleIconBtn extends StatelessWidget {
  const CircleIconBtn({
    super.key,
    required this.icon,
    required this.onPressed,
    this.background,
    this.foreground,
    this.size = 40,
    this.iconSize = 20,
    this.tooltip,
    this.shadow = false,
    this.badge,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? background;
  final Color? foreground;
  final double size;
  final double iconSize;
  final String? tooltip;
  final bool shadow;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background ?? Colors.transparent,
        boxShadow: shadow
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 6, offset: const Offset(0, 2))]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Icon(icon, size: iconSize, color: foreground ?? p.textPrimary),
        ),
      ),
    );
    if (badge != null && badge! > 0) {
      btn = Stack(
        clipBehavior: Clip.none,
        children: [
          btn,
          PositionedDirectional(
            top: -2,
            end: -2,
            child: CountBadge(count: badge!, color: AppColors.rose600),
          ),
        ],
      );
    }
    // Drawn at [size], and at least 48 px to touch.
    btn = MinTapTarget(child: btn);
    if (tooltip != null) btn = Tooltip(message: tooltip!, child: btn);
    return Semantics(container: true, button: true, enabled: onPressed != null, child: btn);
  }
}

/// Header button that switches the language; [label] names the language it switches to.
class LanguageToggleButton extends StatelessWidget {
  const LanguageToggleButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: context.palette.textBody),
        icon: const Icon(Icons.language_rounded, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );
}

class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, this.color = AppColors.primary, this.size = 20});
  final int count;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size)),
        // Only as large as the number, wherever it is placed.
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          // The badge sits on an icon: its number grows only a little with large text.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Text(
              '$count',
              style: TextStyle(color: Colors.white, fontSize: size * 0.6, fontWeight: FontWeight.w700, height: 1),
            ),
          ),
        ),
      );
}
