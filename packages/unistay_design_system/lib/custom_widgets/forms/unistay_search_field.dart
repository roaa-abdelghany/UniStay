import 'package:flutter/material.dart';

class UnistaySearchField extends StatelessWidget {
  const UnistaySearchField({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Search Field');
}
