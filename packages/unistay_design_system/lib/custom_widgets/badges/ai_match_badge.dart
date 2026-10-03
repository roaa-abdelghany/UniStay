import 'package:flutter/material.dart';

class AiMatchBadge extends StatelessWidget {
  const AiMatchBadge({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Ai Match Badge');
}
