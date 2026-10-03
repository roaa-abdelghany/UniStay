import 'package:flutter/material.dart';

class DocumentUploadField extends StatelessWidget {
  const DocumentUploadField({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Text(label ?? 'Document Upload Field');
}
