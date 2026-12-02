import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// A record's documents, each opening in a dialog. A name that is not a file in the account's own
/// folder (an older record's) is only listed.
class VerificationDocuments extends StatelessWidget {
  const VerificationDocuments({super.key, required this.services, required this.record});

  final UniStayServices services;
  final Verification record;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final style = TextStyle(fontSize: 14, color: p.textBody);
    if (record.documents.isEmpty) {
      final deleted = record.documentsDeletedBy(DateTime.now().millisecondsSinceEpoch);
      return Text(deleted ? l.adminDocumentsDeleted : l.adminNoDocuments, style: style);
    }
    final repository = services.verifications;
    final files = repository == null
        ? const <String>[]
        : [
            for (final d in record.documents)
              if (Verification.isDocumentPath(d, record.userId)) d,
          ];
    final names = [
      for (final d in record.documents)
        if (!files.contains(d)) d,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (names.isNotEmpty) Text(l.adminDocuments(names.join(', ')), style: style),
        if (files.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, path) in files.indexed)
                SmallButton(
                  label: l.adminOpenDocument(_name(l, path, i)),
                  icon: Icons.image_outlined,
                  background: p.chip,
                  foreground: p.textPrimary,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _DocumentDialog(
                      repository: repository!,
                      title: _name(l, path, i),
                      path: path,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  /// "Student ID 1": what the file was submitted as, and its place in the list.
  static String _name(AppLocalizations l, String path, int index) {
    final kind = Verification.kindOf(path)?.localized(l) ?? path.split('/').last;
    return '$kind ${index + 1}';
  }
}

/// One document, downloaded with the signed-in administrator's access. The dashboard neither shows
/// nor keeps a link to the file; on the web the Storage plugin itself fetches the bytes through the
/// file's download URL.
class _DocumentDialog extends StatefulWidget {
  const _DocumentDialog({required this.repository, required this.title, required this.path});

  final VerificationRepository repository;
  final String title;
  final String path;

  @override
  State<_DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<_DocumentDialog> {
  late final Future<Uint8List?> _bytes = widget.repository.documentBytes(widget.path);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    Widget message(String text) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: p.textBody)),
          ),
        );
    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.textPrimary)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l.adminClose,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: FutureBuilder<Uint8List?>(
                future: _bytes,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) return message(l.adminDocumentFailed);
                  final bytes = snapshot.data;
                  if (bytes == null) return message(l.adminDocumentMissing);
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    // Pinch or scroll to read small print.
                    child: InteractiveViewer(
                      maxScale: 6,
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => message(l.adminDocumentFailed),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
