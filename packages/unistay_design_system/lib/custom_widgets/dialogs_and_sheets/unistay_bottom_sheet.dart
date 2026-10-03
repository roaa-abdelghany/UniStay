import 'package:flutter/material.dart';

class UnistayBottomSheet extends StatelessWidget {
  const UnistayBottomSheet({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Bottom Sheet');
}
