import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// A field that shows one calendar day (`yyyy-mm-dd`) or [emptyText], opens a date picker when
/// tapped, and has a button to clear the day again. Days run from today to two years ahead.
class OptionalDayField extends StatelessWidget {
  const OptionalDayField({
    super.key,
    required this.value,
    required this.emptyText,
    required this.onChanged,
    this.label,
    this.compact = true,
  });

  final String? value;
  final String emptyText;
  final ValueChanged<String?> onChanged;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = value;
    final field = Material(
      color: p.surfaceMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.borderStrong),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final now = DateTime.now();
                final today = DateTime(now.year, now.month, now.day);
                final lastDay =
                    DateTime(today.year + 2, today.month, today.day);
                // showDatePicker asserts when the initial date is outside [first, last].
                final start = current == null ? today : parseIsoDate(current);
                final initial = start.isBefore(today)
                    ? today
                    : (start.isAfter(lastDay) ? lastDay : start);
                final picked = await showDatePicker(
                  context: context,
                  initialDate: initial,
                  firstDate: today,
                  lastDate: lastDay,
                );
                if (picked != null) onChanged(isoDate(picked));
              },
              child: ConstrainedBox(
                // A tap target of at least 48 logical pixels.
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 16,
                      vertical: compact ? 11 : 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          current == null
                              ? emptyText
                              : isoDateText(context.l10n, current),
                          style: TextStyle(
                            fontSize: 14,
                            color: current == null
                                ? p.textSecondary
                                : p.textPrimary,
                          ),
                        ),
                      ),
                      Icon(Icons.calendar_today_outlined,
                          size: 16, color: p.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (current != null)
            IconButton(
              tooltip: context.l10n.dayClear,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 18, color: p.textSecondary),
              onPressed: () => onChanged(null),
            ),
        ],
      ),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [FieldLabel(label!), field],
    );
  }
}
