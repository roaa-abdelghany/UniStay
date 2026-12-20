import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// What the landlord set: how many beds are free now, and from which day more will be (null: none).
typedef AvailabilityChoice = ({int beds, String? from});

/// Asks how many beds are free and, optionally, from which day. Null when cancelled.
///
/// Starts from the listing's own figures, but never from a guess: a listing with no free bed starts
/// at 1 only because "available" needs one, and the landlord sees and can change that.
Future<AvailabilityChoice?> showAvailabilityDialog(BuildContext context, Property prop,
    {bool markingAvailable = false}) {
  return showDialog<AvailabilityChoice>(
    context: context,
    builder: (_) => _AvailabilityDialog(prop: prop, markingAvailable: markingAvailable),
  );
}

class _AvailabilityDialog extends StatefulWidget {
  const _AvailabilityDialog({required this.prop, required this.markingAvailable});

  final Property prop;
  final bool markingAvailable;

  @override
  State<_AvailabilityDialog> createState() => _AvailabilityDialogState();
}

class _AvailabilityDialogState extends State<_AvailabilityDialog> {
  static const _most = 200;
  late int _beds = widget.markingAvailable ? widget.prop.availableBeds.clamp(1, _most) : widget.prop.availableBeds.clamp(0, _most);
  late String? _from = widget.prop.availableFrom;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return AlertDialog(
      title: Text(l.landlordAvailabilityTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.landlordAvailabilityBeds, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.filledTonal(
                  key: const Key('beds-minus'),
                  tooltip: l.landlordAvailabilityMinus,
                  onPressed: _beds > (widget.markingAvailable ? 1 : 0) ? () => setState(() => _beds--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Text('$_beds',
                      key: const Key('beds-value'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.textPrimary)),
                ),
                IconButton.filledTonal(
                  key: const Key('beds-plus'),
                  tooltip: l.landlordAvailabilityPlus,
                  onPressed: _beds < _most ? () => setState(() => _beds++) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            OptionalDayField(
              value: _from,
              emptyText: l.availableFromNotSet,
              label: l.landlordAvailabilityFrom,
              onChanged: (day) => setState(() => _from = day),
            ),
            const SizedBox(height: 4),
            Text(l.landlordAvailabilityFromHint, style: TextStyle(fontSize: 12, color: p.textSecondary)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.commonCancel)),
        FilledButton(
          key: const Key('availability-save'),
          onPressed: () => Navigator.of(context).pop((beds: _beds, from: _from)),
          child: Text(l.landlordAvailabilitySave),
        ),
      ],
    );
  }
}
