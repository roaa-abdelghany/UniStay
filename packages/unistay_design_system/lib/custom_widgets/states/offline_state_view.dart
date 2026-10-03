import 'package:flutter/material.dart';

class OfflineStateView extends StatelessWidget {
  const OfflineStateView({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Offline State View');
}
