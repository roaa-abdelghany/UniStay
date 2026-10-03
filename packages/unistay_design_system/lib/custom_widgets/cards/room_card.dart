import 'package:flutter/material.dart';

class RoomCard extends StatelessWidget {
  const RoomCard({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Room Card');
}
