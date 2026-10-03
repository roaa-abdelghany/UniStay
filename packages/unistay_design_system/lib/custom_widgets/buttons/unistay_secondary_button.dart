import 'package:flutter/material.dart';

class UnistaySecondaryButton extends StatelessWidget {
  const UnistaySecondaryButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      Text(label ?? 'Unistay Secondary Button');
}
