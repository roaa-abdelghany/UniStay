import 'package:flutter/material.dart';

class UnistayToast extends StatelessWidget {
  const UnistayToast({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Toast');
}
