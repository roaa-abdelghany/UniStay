import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// What the landlord told the student: a reason from [Booking.rejectReasons] ('' when none was
/// picked) and an optional note.
typedef RejectAnswer = ({String reason, String note});

/// Asks to confirm a rejection, with an optional reason and note the student will see. Null when
/// the landlord backs out.
Future<RejectAnswer?> showRejectDialog(BuildContext context) => showDialog<RejectAnswer>(
      context: context,
      builder: (_) => const _RejectDialog(),
    );

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();
  String _reason = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return AlertDialog(
      title: Text(l.landlordRejectRequestTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.landlordRejectRequestBody, style: TextStyle(color: p.textBody)),
            const SizedBox(height: 16),
            Text(l.rejectReasonTitle, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in Booking.rejectReasons)
                  ChoiceChip(
                    key: Key('reject-reason-$r'),
                    label: Text(rejectReasonLabel(l, r)),
                    selected: _reason == r,
                    // Tapping the chosen one again takes it back: a reason is optional.
                    onSelected: (on) => setState(() => _reason = on ? r : ''),
                  ),
              ],
            ),
            if (_reason.isNotEmpty) ...[
              const SizedBox(height: 16),
              TextField(
                key: const Key('reject-note'),
                controller: _note,
                maxLength: Booking.rejectNoteMax,
                maxLines: 3,
                minLines: 2,
                decoration: InputDecoration(labelText: l.rejectNoteLabel, border: const OutlineInputBorder()),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.commonCancel)),
        FilledButton(
          key: const Key('reject-confirm'),
          style: FilledButton.styleFrom(backgroundColor: p.dangerText, foregroundColor: Colors.white),
          onPressed: () => Navigator.of(context).pop((reason: _reason, note: _reason.isEmpty ? '' : _note.text.trim())),
          child: Text(l.commonReject),
        ),
      ],
    );
  }
}
