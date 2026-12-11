import 'package:flutter/material.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../tokens/colors.dart';

/// Small rounded-full pill.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.fontSize = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    this.uppercase = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final double fontSize;
  final EdgeInsets padding;
  final bool uppercase;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: fontSize + 1, color: foreground), const SizedBox(width: 4)],
            Flexible(
              child: Text(
                uppercase ? label.toUpperCase() : label,
                style: TextStyle(color: foreground, fontSize: fontSize, fontWeight: FontWeight.w600, height: 1.3),
              ),
            ),
          ],
        ),
      );
}

/// Available / Few spaces left / Fully Booked badge.
class AvailabilityBadge extends StatelessWidget {
  const AvailabilityBadge({super.key, required this.status, required this.label});

  final AvailabilityStatus status;

  /// Translated label (callers pass `context.l10n.<message>`).
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = switch (status) {
      AvailabilityStatus.available => dark
          ? (AppColors.emerald900.withValues(alpha: 0.4), AppColors.emerald300)
          : (AppColors.emerald100, AppColors.emerald700),
      AvailabilityStatus.fewLeft => dark
          ? (AppColors.amber900.withValues(alpha: 0.4), AppColors.amber300)
          : (AppColors.amber100, AppColors.amber700),
      AvailabilityStatus.fullyBooked => dark
          ? (AppColors.rose950.withValues(alpha: 0.6), AppColors.rose300)
          : (AppColors.rose100, AppColors.rose700),
    };
    return Pill(label: label, background: bg, foreground: fg);
  }
}

/// The pill of a listing an administrator inspected, readable on a photo too. [label] is translated
/// and names the day (callers pass `inspectedText(context.l10n, mark)`).
class InspectedBadge extends StatelessWidget {
  const InspectedBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Pill(
        label: label,
        icon: Icons.verified_outlined,
        background: AppColors.emerald700,
        foreground: Colors.white,
        fontSize: 12,
      );
}

/// Booking status pill. [label] is the translated status (callers pass `status.localized(context.l10n)`).
class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge({super.key, required this.status, required this.label, this.expired = false});
  final BookingStatus status;
  final String label;

  /// A pending request whose date has passed, shown in grey (the caller words [label] to match).
  final bool expired;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = expired
        ? (AppColors.slate200, AppColors.slate700)
        : switch (status) {
            BookingStatus.accepted => (AppColors.emerald100, AppColors.emerald700),
            BookingStatus.rejected || BookingStatus.cancelled => (AppColors.rose100, AppColors.rose700),
            BookingStatus.pending => (AppColors.amber100, AppColors.amber700),
          };
    return Pill(
      label: label,
      background: bg,
      foreground: fg,
      fontSize: 12,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
    );
  }
}

/// Row of five stars.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.rating, this.size = 14, this.spacing = 2});
  final num rating;
  final double size;
  final double spacing;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var n = 1; n <= 5; n++)
            Padding(
              padding: EdgeInsetsDirectional.only(end: n < 5 ? spacing : 0),
              child: Icon(
                n <= rating.round() ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: n <= rating.round() ? AppColors.amber400 : AppColors.slate300,
              ),
            ),
        ],
      );
}

/// ★ 4.8 inline rating.
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, required this.newLabel, this.boxed = false});
  final double rating;

  /// Shown instead of a score when there are no reviews yet.
  final String newLabel;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 14, color: AppColors.amber400),
        const SizedBox(width: 2),
        Text(
          // No reviews yet: a zero rating is not a real score.
          rating > 0 ? rating.toStringAsFixed(1) : newLabel,
          style: TextStyle(
            fontSize: boxed ? 14 : 12,
            fontWeight: FontWeight.w700,
            color: boxed ? (context.isDark ? AppColors.amber300 : AppColors.amber700) : p.textBody,
          ),
        ),
      ],
    );
    if (!boxed) return content;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: context.isDark ? AppColors.amber900.withValues(alpha: 0.3) : AppColors.amber50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: content,
    );
  }
}
