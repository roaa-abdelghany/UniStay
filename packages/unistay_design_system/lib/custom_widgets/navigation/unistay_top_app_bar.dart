import 'package:flutter/material.dart';

class UnistayTopAppBar extends StatelessWidget {
  const UnistayTopAppBar({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Top App Bar');
}
