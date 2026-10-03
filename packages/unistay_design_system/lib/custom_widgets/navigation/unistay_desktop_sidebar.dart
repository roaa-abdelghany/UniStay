import 'package:flutter/material.dart';

class UnistayDesktopSidebar extends StatelessWidget {
  const UnistayDesktopSidebar({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      Text(label ?? 'Unistay Desktop Sidebar');
}
