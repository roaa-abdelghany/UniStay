import 'package:flutter/material.dart';

class UnistayDestructiveButton extends StatelessWidget {
  const UnistayDestructiveButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      Text(label ?? 'Unistay Destructive Button');
}
