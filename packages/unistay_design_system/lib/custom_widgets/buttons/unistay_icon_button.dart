import 'package:flutter/material.dart';

class UnistayIconButton extends StatelessWidget {
  const UnistayIconButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Icon Button');
}
