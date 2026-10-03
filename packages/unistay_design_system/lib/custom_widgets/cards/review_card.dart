import 'package:flutter/material.dart';

class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Review Card');
}
