import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../picked_copies.dart';
import '../shell/app_root.dart';
import '../state/verification_cubit.dart';
import '../widgets/approval_banner.dart';

/// An image the user chose.
typedef PickedDocument = ({String name, Uint8List bytes});

/// Asks the user for images; an empty list when they choose none.
typedef DocumentPicker = Future<List<PickedDocument>> Function();

Future<List<PickedDocument>> _pickFromGallery() async {
  // Scaled down: a document stays readable, and well under the size limit.
  final files = await ImagePicker().pickMultiImage(maxWidth: 2400, maxHeight: 2400, imageQuality: 90);
  return readPickedDocuments(files);
}

/// The first [Verification.maxDocuments] of [files], read into memory. The picker's copies of every
/// file are then deleted, whether or not reading worked: pictures of identity documents are not left
/// on the device, and nothing later (sending them, or giving up) needs the files.
Future<List<PickedDocument>> readPickedDocuments(List<XFile> files) async {
  try {
    return [
      for (final file in files.take(Verification.maxDocuments)) (name: file.name, bytes: await file.readAsBytes()),
    ];
  } finally {
    // Only after all are read: two pictures of the same name can share one scaled copy.
    await deletePickedCopies([for (final file in files) file.path]);
  }
}

/// The account's verification: its status, the administrator's note, and, when documents may be
/// sent, choosing and sending them. Opened from Profile in both apps.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, this.picker = _pickFromGallery});

  /// Tests pass their own, in place of the device's gallery.
  final DocumentPicker picker;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _chosen = <VerificationAttachment>[];
  bool _busy = false;

  Future<void> _add(VerificationDocumentKind kind) async {
    if (_busy) return;
    final l = context.l10n;
    final List<PickedDocument> picked;
    try {
      picked = await widget.picker();
    } catch (_) {
      if (mounted) showToast(context, l.verificationPickFailed, ToastType.error);
      return;
    }
    if (!mounted) return;
    for (final file in picked) {
      if (_chosen.length >= Verification.maxDocuments) break;
      if (imageContentType(file.name) == null) {
        showToast(context, l.failurePhotoType, ToastType.error);
      } else if (file.bytes.length >= Verification.maxDocumentBytes) {
        showToast(context, l.failurePhotoTooLarge, ToastType.error);
      } else {
        setState(() => _chosen.add(VerificationAttachment(kind: kind, fileName: file.name, bytes: file.bytes)));
      }
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l = context.l10n;
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    setState(() => _busy = true);
    try {
      await context.services.actions.submitVerification(me, [..._chosen]);
      if (!mounted) return;
      setState(_chosen.clear);
      showToast(context, l.verificationSubmitted);
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(l, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, l.verificationSubmitFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final state = context.watch<VerificationCubit>().state;
    final me = context.watch<SessionCubit>().state.profile;
    if (me == null) return const SizedBox.shrink();
    final record = state.record;
    final note = record?.note ?? '';
    final now = DateTime.now().millisecondsSinceEpoch;
    final end = record?.expiresAt ?? 0;
    // The date an approval ends, or ended; none for another status.
    final endText = end == 0
        ? null
        : switch (state.currentStatus) {
            VerificationStatus.approved => l.verificationValidUntil(cairoDateText(l, end)),
            VerificationStatus.expired => l.verificationExpiredOn(cairoDateText(l, end)),
            _ => null,
          };

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.verificationTitle),
      body: state.loading
          ? const Center(child: CircularProgressIndicator())
          : state.failed
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorState(
                    title: l.verificationLoadFailed,
                    retryLabel: l.commonRetry,
                    onRetry: context.read<VerificationCubit>().retry,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SurfaceCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Pill(
                            label: state.currentStatus.localized(l),
                            background: p.primarySoft,
                            foreground: p.primaryText,
                          ),
                          const SizedBox(height: 8),
                          Text(verificationRecordText(l, record),
                              style: TextStyle(fontSize: 14, color: p.textBody)),
                          if (endText != null) ...[
                            const SizedBox(height: 4),
                            Text(endText, style: TextStyle(fontSize: 14, color: p.textBody)),
                          ],
                          if (record != null && record.documentsDeletedBy(now)) ...[
                            const SizedBox(height: 4),
                            Text(l.verificationDocumentsDeleted,
                                style: TextStyle(fontSize: 14, color: p.textSecondary)),
                          ],
                          // The note belongs to the decision: an approval may carry none.
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(l.verificationAdminNote(context.inSentence(note)),
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SurfaceCard(
                      color: p.primarySoft,
                      shadow: false,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 18, color: p.primaryText),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.verificationPrivacyTitle,
                                    style: TextStyle(
                                        fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                                const SizedBox(height: 2),
                                Text(l.verificationPrivacyBody,
                                    style: TextStyle(fontSize: 14, height: 1.5, color: p.textBody)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (state.status.canSubmit) ..._form(context, me),
                  ],
                ),
    );
  }

  List<Widget> _form(BuildContext context, UserProfile me) {
    final p = context.palette;
    final l = context.l10n;
    final full = _chosen.length >= Verification.maxDocuments;
    final complete = VerificationDocumentKind.complete(me.role, _chosen.map((a) => a.kind));
    return [
      const SizedBox(height: 16),
      Text(me.isLandlord ? l.verificationAskLandlord : l.verificationAskStudent,
          style: TextStyle(fontSize: 14, color: p.textBody)),
      const SizedBox(height: 4),
      Text(l.verificationPhotoCount(_chosen.length, Verification.maxDocuments),
          style: TextStyle(fontSize: 12, color: p.textSecondary)),
      for (final kind in VerificationDocumentKind.forRole(me.role)) ...[
        const SizedBox(height: 12),
        SurfaceCard(
          key: ValueKey(kind),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kind.localized(l),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final a in _chosen.where((a) => a.kind == kind))
                    _Thumbnail(
                      key: ObjectKey(a),
                      attachment: a,
                      onRemove: _busy ? null : () => setState(() => _chosen.remove(a)),
                    ),
                  SmallButton(
                    label: l.verificationAddPhoto,
                    icon: Icons.add_a_photo_outlined,
                    onPressed: _busy || full ? null : () => _add(kind),
                    background: p.primarySoft,
                    foreground: p.primaryText,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      PrimaryButton(
        label: l.verificationSubmit,
        loading: _busy,
        fontSize: 14,
        onPressed: complete ? _submit : null,
      ),
    ];
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({super.key, required this.attachment, required this.onRemove});

  final VerificationAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              attachment.bytes,
              width: 96,
              height: 72,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 96,
                height: 72,
                color: context.palette.chip,
                child: Icon(Icons.image_outlined, color: context.palette.textMuted),
              ),
            ),
          ),
          // Inside the picture, where the whole of its touch area counts.
          PositionedDirectional(
            top: 0,
            end: 0,
            child: CircleIconBtn(
              icon: Icons.close_rounded,
              size: 24,
              iconSize: 14,
              tooltip: context.l10n.verificationRemovePhoto,
              background: Colors.black87,
              foreground: Colors.white,
              onPressed: onRemove,
            ),
          ),
        ],
      );
}
