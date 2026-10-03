import 'package:flutter/material.dart';

class BedSlotItem extends StatelessWidget {
  const BedSlotItem({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Bed Slot Item');
}
