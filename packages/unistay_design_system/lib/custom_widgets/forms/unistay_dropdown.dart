import 'package:flutter/material.dart';

class UnistayDropdown extends StatelessWidget {
  const UnistayDropdown({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Dropdown');
}
