import 'package:flutter/material.dart';

class ContextualAuthSheet extends StatelessWidget {
  const ContextualAuthSheet({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Contextual Auth Sheet');
}
