import 'package:flutter/material.dart';

class UnistayLoadingButton extends StatelessWidget {
  const UnistayLoadingButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Unistay Loading Button');
}
