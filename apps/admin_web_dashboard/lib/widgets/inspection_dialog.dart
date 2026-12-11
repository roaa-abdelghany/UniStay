import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks for the day of an inspection (today unless changed) and a short note. Returns the mark to
/// record, or null when the admin cancels.
Future<Inspection?> askForInspection(BuildContext context, {required DateTime now}) =>
    showDialog<Inspection>(
      context: context,
      builder: (_) => _InspectionDialog(today: Inspection.latestDay(now)),
    );

class _InspectionDialog extends StatefulWidget {
  const _InspectionDialog({required this.today});

  /// The latest day that can be chosen.
  final DateTime today;

  @override
  State<_InspectionDialog> createState() => _InspectionDialogState();
}

class _InspectionDialogState extends State<_InspectionDialog> {
  final _note = TextEditingController();
  late DateTime _day = widget.today;
  bool _missing = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(widget.today.year - 2),
      lastDate: widget.today,
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  void _confirm() {
    final note = _note.text.trim();
    if (note.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.of(context)
        .pop(Inspection(date: isoDate(_day), note: note, at: DateTime.now().millisecondsSinceEpoch));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.adminInspectTitle,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.textPrimary)),
              const SizedBox(height: 8),
              Text(l.adminInspectMessage, style: TextStyle(fontSize: 14, color: p.textBody)),
              const SizedBox(height: 12),
              Text(l.adminInspectionDate, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _pickDay,
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(isoDateText(l, isoDate(_day))),
              ),
              const SizedBox(height: 12),
              UniTextField(
                controller: _note,
                label: l.adminInspectionNote,
                minLines: 2,
                maxLines: 4,
                maxLength: Inspection.maxNoteLength,
              ),
              if (_missing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(l.adminInspectionNoteRequired,
                      style: TextStyle(fontSize: 14, color: context.palette.dangerText)),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  SmallButton(
                    label: l.adminMarkInspected,
                    onPressed: _confirm,
                    background: AppColors.primary,
                    foreground: Colors.white,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
