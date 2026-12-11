import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../screens/user_detail.dart';
import 'admin_ui.dart';

/// Warns the reviewer that other accounts have this account's phone number, or one of the documents
/// it submitted. Each warning opens those accounts. It informs only: nothing is blocked.
class ReusedIdentityWarnings extends StatefulWidget {
  const ReusedIdentityWarnings({
    super.key,
    required this.services,
    required this.adminId,
    required this.userId,
    this.onChanged,
  });

  final UniStayServices services;
  final String adminId;
  final String userId;

  /// Called when something was changed on one of the accounts opened from a warning.
  final VoidCallback? onChanged;

  @override
  State<ReusedIdentityWarnings> createState() => _ReusedIdentityWarningsState();
}

class _ReusedIdentityWarningsState extends State<ReusedIdentityWarnings> {
  late final Stream<VerificationFlags?> _flags = widget.services.admin.watchVerificationFlags(widget.userId);

  Future<void> _open(String title, List<String> accounts, {required bool more}) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _AccountsDialog(
        services: widget.services,
        adminId: widget.adminId,
        title: title,
        accounts: accounts,
        more: more,
      ),
    );
    if (changed == true && mounted) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<VerificationFlags?>(
        stream: _flags,
        builder: (context, snapshot) {
          final l = context.l10n;
          final p = context.palette;
          // Said, so that a missing warning is not read as "nothing is shared".
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l.adminReuseCheckFailed, style: TextStyle(fontSize: 14, color: context.palette.dangerText)),
            );
          }
          final flags = snapshot.data;
          if (flags == null || flags.isEmpty) return const SizedBox.shrink();
          Widget warning(String label, List<String> accounts, bool more) => SmallButton(
                label: label,
                icon: Icons.warning_amber_rounded,
                background: context.isDark ? AppColors.amber900.withValues(alpha: 0.4) : AppColors.amber100,
                foreground: context.isDark ? AppColors.amber300 : p.textPrimary,
                onPressed: () => _open(label, accounts, more: more),
              );
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (flags.samePhone.isNotEmpty) warning(l.adminSamePhone, flags.samePhone, flags.samePhoneMore),
                if (flags.sameDocument.isNotEmpty)
                  warning(l.adminSameDocument, flags.sameDocument, flags.sameDocumentMore),
              ],
            ),
          );
        },
      );
}

/// The accounts behind one warning, each opening its detail. Pops `true` when one was changed.
class _AccountsDialog extends StatefulWidget {
  const _AccountsDialog({
    required this.services,
    required this.adminId,
    required this.title,
    required this.accounts,
    required this.more,
  });

  final UniStayServices services;
  final String adminId;
  final String title;
  final List<String> accounts;

  /// Further accounts share it than [accounts] names.
  final bool more;

  @override
  State<_AccountsDialog> createState() => _AccountsDialogState();
}

class _AccountsDialogState extends State<_AccountsDialog> {
  late Future<List<AdminUser?>> _users = _load();
  bool _changed = false;

  Future<List<AdminUser?>> _load() => Future.wait(widget.accounts.map(widget.services.admin.user));

  // In a block: setState refuses a callback that returns the future.
  void _reload() => setState(() {
        _users = _load();
      });

  Future<void> _open(AdminUser user) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => UserDetailDialog(services: widget.services, adminId: widget.adminId, user: user),
    );
    if (changed != true || !mounted) return;
    _changed = true;
    _reload();
  }

  void _close() => Navigator.of(context).pop(_changed);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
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
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.textPrimary)),
                  ),
                  IconButton(icon: const Icon(Icons.close), tooltip: l.adminClose, onPressed: _close),
                ],
              ),
              Text(l.adminReuseNotice, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              if (widget.more) ...[
                const SizedBox(height: 4),
                Text(l.adminReuseMore, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textBody)),
              ],
              const SizedBox(height: 12),
              FutureBuilder<List<AdminUser?>>(
                future: _users,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final users = snapshot.data;
                  if (snapshot.hasError || users == null) {
                    return EmptyState(
                      icon: Icons.error_outline,
                      title: l.adminUsersLoadFailed,
                      actionLabel: l.commonTryAgain,
                      onAction: _reload,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, user) in users.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: user == null
                              ? SurfaceCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(l.adminReuseNoProfile, style: TextStyle(color: p.textBody)),
                                      Text(widget.accounts[i],
                                          style: TextStyle(fontSize: 14, color: p.textSecondary)),
                                    ],
                                  ),
                                )
                              : _AccountRow(user: user, onTap: () => _open(user)),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return SurfaceCard(
      onTap: onTap,
      child: Row(
        children: [
          InitialsAvatar(name: user.profile.name, url: user.profile.avatarUrl, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UserText(personNameText(l, user.profile.name),
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                Text(user.profile.email, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    NeutralPill(user.profile.role.localized(l)),
                    if (user.status != VerificationStatus.none) VerificationPill(user.status),
                    if (user.isSuspended) DangerPill(l.adminSuspended),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: p.textMuted),
        ],
      ),
    );
  }
}
