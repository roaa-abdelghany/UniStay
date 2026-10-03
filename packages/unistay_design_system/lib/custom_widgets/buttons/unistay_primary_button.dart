import 'package:flutter/material.dart';

class UnistayPrimaryButton extends StatelessWidget {
  const UnistayPrimaryButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Primary Button');
}
