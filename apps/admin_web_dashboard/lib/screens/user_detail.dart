import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';

/// Own-API account details and suspension moderation. Unsupported Firebase-backed data is omitted.
class UserDetailDialog extends StatefulWidget {
  const UserDetailDialog(
      {super.key,
      required this.services,
      required this.adminId,
      required this.user});

  final UniStayServices services;
  final String adminId;
  final AdminUser user;

  @override
  State<UserDetailDialog> createState() => _UserDetailDialogState();
}

class _UserDetailDialogState extends State<UserDetailDialog> {
  late Suspension? _suspension = widget.user.suspension;
  bool _changed = false;
  bool _busy = false;

  UserProfile get _profile => widget.user.profile;

  Future<void> _suspend() async {
    final l = context.l10n;
    final reason = await askForReason(
      context,
      title: l.adminSuspendTitle,
      message: l.adminSuspendEffect,
      fieldLabel: l.adminReasonLabel,
      confirmLabel: l.adminSuspend,
      danger: true,
    );
    if (reason == null || !mounted) return;
    await _run(() async {
      await widget.services.admin.suspend(_profile.id,
          reason: reason, adminId: widget.adminId, summary: _profile.name);
      _suspension = Suspension(
        userId: _profile.id,
        reason: reason,
        adminId: widget.adminId,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
    }, l.adminUserSuspended);
  }

  Future<void> _restore() async {
    await _run(() async {
      await widget.services.admin.restore(_profile.id,
          adminId: widget.adminId, summary: _profile.name);
      _suspension = null;
    }, context.l10n.adminUserRestored);
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      if (mounted) showToast(context, done);
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.adminActionFailed, ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close() => Navigator.of(context).pop(_changed);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final isSelf = _profile.id == widget.adminId;
    String orMissing(String v) => v.trim().isEmpty ? l.adminNotProvided : v;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Dialog(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  InitialsAvatar(name: _profile.name, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        UserText(personNameText(l, _profile.name),
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            NeutralPill(_profile.role.localized(l)),
                            if (_suspension != null)
                              DangerPill(l.adminSuspended),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: l.adminClose,
                      onPressed: _close),
                ],
              ),
              const SizedBox(height: 16),
              InfoRow(label: l.adminEmailLabel, value: _profile.email),
              InfoRow(
                  label: l.adminUserPhone,
                  value: context.inSentence(orMissing(_profile.phone))),
              const SizedBox(height: 16),
              SectionTitle(l.adminSuspend),
              if (isSelf)
                Text(l.adminCannotSuspendSelf,
                    style: TextStyle(color: p.textSecondary))
              else ...[
                if (_suspension != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        l.adminNoteShown(
                            context.inSentence(_suspension!.reason)),
                        style: TextStyle(color: p.textBody)),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l.adminSuspendEffect,
                        style: TextStyle(fontSize: 14, color: p.textSecondary)),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SmallButton(
                    label:
                        _suspension == null ? l.adminSuspend : l.adminRestore,
                    onPressed: _busy
                        ? null
                        : (_suspension == null ? _suspend : _restore),
                    background: _suspension == null
                        ? AppColors.rose600
                        : AppColors.primary,
                    foreground: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
