import 'package:flutter/material.dart';

class LandlordCard extends StatelessWidget {
  const LandlordCard({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Landlord Card');
}
