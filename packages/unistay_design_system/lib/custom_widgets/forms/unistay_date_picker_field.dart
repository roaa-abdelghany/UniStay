import 'package:flutter/material.dart';

class UnistayDatePickerField extends StatelessWidget {
  const UnistayDatePickerField({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      Text(label ?? 'Unistay Date Picker Field');
}
