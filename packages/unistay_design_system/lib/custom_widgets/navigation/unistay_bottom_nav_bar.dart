import 'package:flutter/material.dart';

class UnistayBottomNavBar extends StatelessWidget {
  const UnistayBottomNavBar({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Bottom Nav Bar');
}
