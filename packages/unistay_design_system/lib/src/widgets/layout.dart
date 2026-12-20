import 'package:flutter/material.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../tokens/colors.dart';
import '../tokens/layout_sizes.dart';
import 'buttons.dart';

/// Decode width for network images: the logical width (430 when unknown or unbounded)
/// at device pixels, with headroom so sharp rendering survives small resizes.
int _decodeWidth(BuildContext context, double? width) {
  final logical = width != null && width.isFinite && width > 0 ? width : 430.0;
  return (logical * MediaQuery.devicePixelRatioOf(context) * 1.5).round();
}

/// A line of [start], which takes the room, and [end], which keeps its own width at the end, up to
/// [maxEnd] of the line: beyond that it wraps (or cuts itself short) instead of overflowing.
class EndedRow extends StatelessWidget {
  const EndedRow({
    super.key,
    required this.start,
    required this.end,
    this.maxEnd = 0.5,
    this.gap = 0,
  });

  final Widget start;
  final Widget end;
  final double maxEnd;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(child: start),
            SizedBox(width: gap),
            ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * maxEnd), child: end),
          ],
        ),
      );
}

/// White sticky header with a back chevron and title (sub-screens).
class SubHeader extends StatelessWidget implements PreferredSizeWidget {
  const SubHeader({super.key, required this.title, this.onBack, this.trailing, this.onTitleTap, this.titleTooltip});

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  /// Makes the title a button, marked with an arrow; [titleTooltip] says what it opens.
  final VoidCallback? onTitleTap;
  final String? titleTooltip;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = Text(
      title,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary),
    );
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            // The header has a fixed height, so large text is capped (as in Material's AppBar).
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    CircleIconBtn(
                      // Mirrors itself in right-to-left layouts.
                      icon: Icons.chevron_left_rounded,
                      onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      iconSize: 24,
                      foreground: p.textBody,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: onTitleTap == null
                          ? heading
                          : Align(
                              alignment: AlignmentDirectional.centerStart,
                              // A surface of its own, so that the ink shows over the header's colour.
                              child: Material(
                                type: MaterialType.transparency,
                                child: Tooltip(
                                  message: titleTooltip ?? title,
                                  child: Semantics(
                                    button: true,
                                    child: InkWell(
                                      onTap: onTitleTap,
                                      borderRadius: BorderRadius.circular(12),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(minHeight: 48),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(child: heading),
                                            // Mirrors itself in right-to-left layouts.
                                            Icon(Icons.chevron_right_rounded, size: 20, color: p.textSecondary),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                    if (trailing != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth * 0.55),
                        child: Padding(padding: const EdgeInsetsDirectional.only(end: 4), child: trailing),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White header with a large bold title (tab screens: Saved, Messages, ...).
class TitleHeader extends StatelessWidget implements PreferredSizeWidget {
  const TitleHeader({super.key, required this.title, this.trailing, this.bottom});

  final String title;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(bottom == null ? 62 : 112);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1))],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(16, 7, 16, bottom == null ? 7 : 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The header has a fixed height, so the title stays on one line and large text is capped
              // (as in Material's AppBar).
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                // Room for a button of 48 px beside the title.
                child: SizedBox(
                  height: AppLayout.minTouchTarget,
                  child: EndedRow(
                    start: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.textPrimary),
                    ),
                    end: trailing ?? const SizedBox.shrink(),
                  ),
                ),
              ),
              if (bottom != null) ...[const SizedBox(height: 12), bottom!],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Featured Properties ........ See all"
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary));
    return Padding(
      padding: EdgeInsets.only(bottom: action == null ? 10 : 0),
      child: action == null
          ? SizedBox(width: double.infinity, child: heading)
          : EndedRow(
              start: heading,
              end: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: p.primaryText,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(action!,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
    );
  }
}

/// White rounded card with a subtle border and shadow.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
    this.radius = 16,
    this.color,
    this.borderColor,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 3, offset: const Offset(0, 1))]
            : null,
      ),
      child: Material(
        color: color ?? p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor ?? p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Profile menu row: tinted icon tile, label, optional badge, chevron.
class ProfileRow extends StatelessWidget {
  const ProfileRow({super.key, required this.icon, required this.label, required this.onTap, this.badge});

  final IconData icon;
  final String label;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      onTap: onTap,
      shadow: false,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 18, color: p.primaryText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
          ),
          if (badge != null)
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(999)),
                child: Text(badge!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primaryText)),
              ),
            ),
          const SizedBox(width: 8),
          // Mirrors itself in right-to-left layouts.
          Icon(Icons.chevron_right_rounded, size: 18, color: p.textMuted),
        ],
      ),
    );
  }
}

/// Network image with the prototype's fallback placeholder.
class NetImage extends StatelessWidget {
  const NetImage({super.key, required this.url, this.width, this.height, this.radius = 0, this.fit = BoxFit.cover});

  final String? url;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Container(
          width: width,
          height: height,
          color: AppColors.primary,
          alignment: Alignment.center,
          child: const Icon(Icons.home_work_outlined, color: Colors.white70),
        );
    final img = (url == null || url!.isEmpty)
        ? placeholder()
        : Image.network(
            // A card asks for a copy that fits it (only Cloudinary links can be resized).
            width == null ? url! : ImageUrl.thumbnail(url!, (width! * MediaQuery.devicePixelRatioOf(context)).ceil()),
            width: width,
            height: height,
            fit: fit,
            cacheWidth: _decodeWidth(context, width),
            errorBuilder: (_, __, ___) => placeholder(),
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : Container(width: width, height: height, color: context.palette.chip),
          );
    return radius == 0 ? img : ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
  }
}

/// Circle avatar from a URL or initials.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 44,
    this.background,
    this.foreground = AppColors.primary,
    this.border,
  });

  final String name;
  final String? url;
  final double size;
  final Color? background;
  final Color foreground;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final bg = background ?? (context.isDark ? AppColors.slate800 : AppColors.blue100);
    final initials = Center(
      child: Text(initialsOf(name),
          style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: size * 0.32)),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: border == null ? null : Border.all(color: border!, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null || url!.isEmpty
          ? initials
          : Image.network(
              url!,
              fit: BoxFit.cover,
              cacheWidth: _decodeWidth(context, size),
              errorBuilder: (_, __, ___) => initials,
            ),
    );
  }
}

/// Centered empty state with icon, title, optional subtitle and action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.boxed = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool boxed;

  @override
  Widget build(BuildContext context) => StatePanel(
        icon: icon,
        title: title,
        subtitle: subtitle,
        actionLabel: actionLabel,
        onAction: onAction,
        boxed: boxed,
      );
}

/// What [EmptyState] and `ErrorState` draw: an icon, a title, a line and a button, centred.
class StatePanel extends StatelessWidget {
  const StatePanel({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.boxed = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: p.textMuted),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textSecondary)),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 12),
            SmallButton(
              label: actionLabel!,
              onPressed: onAction,
              background: AppColors.primary,
              foreground: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            ),
          ],
        ],
      ),
    );
    if (!boxed) return content;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: content,
    );
  }
}

/// Map price-tag pin (`EGP 3.8K` + little diamond tail). It shrinks to the room its marker gives it
/// (see [markerSize]), so it never spills over.
class PriceTagPin extends StatelessWidget {
  const PriceTagPin({super.key, required this.label, required this.active, this.fontSize = 12});
  final String label;
  final bool active;
  final double fontSize;

  /// The room a map marker gives a pin: it grows with large text, up to a limit, and is always at
  /// least 48 px to touch.
  static Size markerSize(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 2.0);
    return Size(128 * scale, 48 + 16 * (scale - 1));
  }

  @override
  Widget build(BuildContext context) {
    final c = active ? AppColors.navy : AppColors.primary;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(8),
              border: active ? Border.all(color: Colors.white, width: 2) : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 6, offset: const Offset(0, 2))
              ],
            ),
            child: Text(label,
                maxLines: 1,
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: fontSize)),
          ),
          Transform.translate(
            offset: const Offset(0, -4),
            child: Transform.rotate(angle: 0.785398, child: Container(width: 8, height: 8, color: c)),
          ),
        ],
      ),
    );
  }
}

/// Places [child] centred on a percentage position inside a Stack.
class PercentPositioned extends StatelessWidget {
  const PercentPositioned({
    super.key,
    required this.xPercent,
    required this.yPercent,
    required this.size,
    required this.child,
    this.anchorBottom = false,
  });

  final double xPercent;
  final double yPercent;
  final Size size;
  final Widget child;

  /// Anchor at the bottom-centre (pins) instead of the centre.
  final bool anchorBottom;

  @override
  Widget build(BuildContext context) => Positioned(
        left: size.width * xPercent / 100,
        top: size.height * yPercent / 100,
        child: FractionalTranslation(
          translation: Offset(-0.5, anchorBottom ? -1 : -0.5),
          child: child,
        ),
      );
}


/// The header of a main tab: a heading with a line under it, an optional pill or button at the end and an optional
/// widget below (a search box). It follows [TitleHeader] but grows with its content, so it is placed in a column and
/// not in `Scaffold.appBar`.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key, required this.title, this.subtitle, this.trailing, this.bottom});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1))],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(16, 10, 16, bottom == null ? 10 : 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.textPrimary),
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: p.textMuted),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 12), Flexible(child: trailing!)],
                ],
              ),
              if (bottom != null) ...[const SizedBox(height: 12), bottom!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A small rounded button with an icon and a label, for the end of a [BrandHeader].
class HeaderPill extends StatelessWidget {
  const HeaderPill({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surfaceMuted,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppLayout.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: p.primaryText),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primaryText),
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
