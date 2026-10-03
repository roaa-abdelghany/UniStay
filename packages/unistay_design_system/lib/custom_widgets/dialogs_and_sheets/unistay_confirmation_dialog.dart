import 'package:flutter/material.dart';

class UnistayConfirmationDialog extends StatelessWidget {
  const UnistayConfirmationDialog({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      Text(label ?? 'Unistay Confirmation Dialog');
}
