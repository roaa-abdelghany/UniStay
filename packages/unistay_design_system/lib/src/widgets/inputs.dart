import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/colors.dart';
import '../tokens/layout_sizes.dart';
import 'motion.dart';
import 'tap_target.dart';

/// Small bold label above a form field.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.bottom = 4, this.fontSize = 14});
  final String text;
  final double bottom;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Text(
          text,
          style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600, color: context.palette.textSecondary),
        ),
      );
}

/// Rounded-xl filled text field with optional label.
class UniTextField extends StatelessWidget {
  const UniTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.keyboardType,
    this.obscureText = false,
    this.suffix,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.fontSize = 14,
    this.validator,
    this.dense = false,
    this.prefixIcon,
    this.maxLength,
    this.autofillHints,
    this.focusNode,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffix;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final double fontSize;
  final FormFieldValidator<String>? validator;
  final bool dense;
  final IconData? prefixIcon;

  /// Hard character cap enforced by input formatting (no counter is shown).
  final int? maxLength;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final field = TextFormField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      obscureText: obscureText,
      maxLines: obscureText ? 1 : maxLines,
      minLines: minLines,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      textInputAction: textInputAction,
      validator: validator,
      autofillHints: autofillHints,
      inputFormatters: maxLength == null ? null : [LengthLimitingTextInputFormatter(maxLength)],
      style: TextStyle(fontSize: fontSize, color: p.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: fontSize, color: p.textMuted),
        suffixIcon: suffix,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18, color: p.textMuted),
        contentPadding: dense
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 14)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [FieldLabel(label!), field],
    );
  }
}

/// Dropdown styled like the prototype's `<select>`.
class UniDropdown<T> extends StatelessWidget {
  const UniDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.labelOf,
    this.label,
    this.fontSize = 14,
    this.bold = false,
    this.dense = false,
  });

  final T value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T) labelOf;
  final String? label;
  final double fontSize;
  final bool bold;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final box = Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 12 : 16),
      decoration: BoxDecoration(
        color: p.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borderStrong),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: items.contains(value) ? value : null,
          isExpanded: true,
          dropdownColor: p.surface,
          borderRadius: BorderRadius.circular(12),
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          style: TextStyle(
            fontSize: fontSize,
            color: p.textPrimary,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          ),
          items: [
            for (final i in items)
              DropdownMenuItem<T>(value: i, child: Text(labelOf(i), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
    if (label == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [FieldLabel(label!), box],
    );
  }
}

/// Grey container with equal-width options; the selected one is filled blue.
/// Used for Student/Landlord, Visit/Booking, Upcoming/History, Terms/Privacy.
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
    this.fontSize = 14,
    this.height = 48,
  });

  final T value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.isDark ? AppColors.slate900 : AppColors.slate100,
        borderRadius: BorderRadius.circular(12),
      ),
      // The segments are as tall as the one that needs the most room.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in options)
              Expanded(
                child: Semantics(
                  container: true,
                  button: true,
                  selected: o == value,
                  inMutuallyExclusiveGroup: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => onChanged(o),
                      child: AnimatedContainer(
                        duration: motionDuration(context, const Duration(milliseconds: 180)),
                        constraints: BoxConstraints(minHeight: math.max(height, AppLayout.minTouchTarget)),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: o == value ? AppColors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: o == value
                              ? [
                                  BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 3,
                                      offset: const Offset(0, 1))
                                ]
                              : null,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        // A second line where large text or a narrow segment needs one.
                        child: Text(
                          labelOf(o),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: fontSize,
                            fontWeight: FontWeight.w700,
                            color: o == value ? Colors.white : p.textBody,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of a few large choices shown side by side: an icon, a title and up to two short lines. The
/// selected one is outlined and tinted.
class SelectCard extends StatelessWidget {
  const SelectCard({
    super.key,
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.highlight,
    this.caption,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  /// The line that stands out under the title.
  final String? highlight;

  /// The quiet last line.
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final radius = BorderRadius.circular(16);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: still ? Duration.zero : const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: selected ? p.primarySoft : p.surface,
            borderRadius: radius,
            // The same width either way, so selecting does not move the content.
            border: Border.all(color: selected ? p.primaryText : p.border, width: 2),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary : p.chip,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 16, color: selected ? Colors.white : p.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Text(title,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    if (highlight != null) ...[
                      const SizedBox(height: 4),
                      Text(highlight!,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText)),
                    ],
                    if (caption != null) ...[
                      const SizedBox(height: 2),
                      Text(caption!, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                    ],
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

/// Selectable rounded-full chip (room type, gender, amenities, time slots).
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    this.radius = 999,
    this.fontSize = 14,
    this.expand = false,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Shown before the label.
  final IconData? icon;
  final EdgeInsets padding;
  final double radius;
  final double fontSize;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final foreground = selected ? Colors.white : p.textBody;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600, color: foreground),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: MinTapTarget(
        child: Material(
          color: selected ? AppColors.primary : p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: selected ? AppColors.primary : p.borderStrong),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: Padding(
              padding: padding,
              child: icon == null
                  ? text
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16, color: foreground),
                        const SizedBox(width: 6),
                        Flexible(child: text),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grey rounded search input with a leading magnifier and optional clear.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    this.onChanged,
    this.onSubmitted,
    this.showClear = false,
    this.onClear,
  });

  final TextEditingController controller;
  final String hint;

  /// Tooltip of the clear button (shown when [showClear] is true).
  final String clearTooltip;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool showClear;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: TextStyle(fontSize: 14, color: p.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: p.textMuted),
        fillColor: p.chip,
        filled: true,
        prefixIcon: Icon(Icons.search_rounded, size: 18, color: p.textMuted),
        suffixIcon: showClear
            ? IconButton(
                icon: Icon(Icons.close_rounded, size: 18, color: p.textMuted),
                tooltip: clearTooltip,
                onPressed: onClear,
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
    );
  }
}
