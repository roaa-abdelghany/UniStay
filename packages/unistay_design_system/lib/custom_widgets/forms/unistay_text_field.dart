import 'package:flutter/material.dart';

class UnistayTextField extends StatelessWidget {
  const UnistayTextField({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Text Field');
}
