import 'package:flutter/material.dart';

class UnistaySwitch extends StatelessWidget {
  const UnistaySwitch({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Switch');
}
