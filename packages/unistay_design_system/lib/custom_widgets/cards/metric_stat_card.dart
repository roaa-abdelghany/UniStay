import 'package:flutter/material.dart';

class MetricStatCard extends StatelessWidget {
  const MetricStatCard({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Metric Stat Card');
}
