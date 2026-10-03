import 'package:flutter/material.dart';

class PropertyCardCompact extends StatelessWidget {
  const PropertyCardCompact({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Property Card Compact');
}
