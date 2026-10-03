import 'package:flutter/material.dart';

class PriceAnalysisBadge extends StatelessWidget {
  const PriceAnalysisBadge({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Price Analysis Badge');
}
