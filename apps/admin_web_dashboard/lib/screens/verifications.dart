import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';
import '../widgets/reused_identity.dart';
import '../widgets/verification_documents.dart';

/// The approval queue: accounts waiting for a decision first, with the other states a filter away.
class VerificationsScreen extends StatefulWidget {
  const VerificationsScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<VerificationsScreen> createState() => _VerificationsScreenState();
}

class _VerificationsScreenState extends State<VerificationsScreen> {
  /// `null` shows every record.
  VerificationStatus? _filter = VerificationStatus.pending;
  int _limit = PageSizes.verifications;

  /// The records of the chosen filter, and whether the page asked for last has arrived.
  List<Verification>? _records;
  bool _loading = true;
  bool _failed = false;

  /// The exact number of records of each status; null until read.
  Map<VerificationStatus, int>? _counts;
  int _countRun = 0;

  StreamSubscription<List<Verification>>? _list;

  /// The newest submission, so that the counts follow one that arrives under another filter.
  StreamSubscription<List<Verification>>? _newest;

  @override
  void initState() {
    super.initState();
    _listen();
    _newest = widget.services.admin.watchVerifications(limit: 1).listen((_) => _count(), onError: (Object _) {});
  }

  @override
  void dispose() {
    _list?.cancel();
    _newest?.cancel();
    super.dispose();
  }

  void _listen() {
    _list?.cancel();
    _loading = true;
    _list = widget.services.admin.watchVerifications(status: _filter, limit: _limit).listen(
      (records) {
        setState(() {
          _records = records;
          _loading = false;
          _failed = false;
        });
        _count();
      },
      onError: (Object _) => setState(() {
        _failed = true;
        _loading = false;
      }),
    );
  }

  /// Counted by the server, so that the numbers stay exact however few records are loaded.
  Future<void> _count() async {
    final run = ++_countRun;
    Map<VerificationStatus, int>? counts;
    try {
      counts = await widget.services.admin.verificationCounts();
    } catch (_) {
      // Shown as unknown rather than as an old number.
    }
    if (mounted && run == _countRun) setState(() => _counts = counts);
  }

  void _retry() => setState(() {
        _failed = false;
        _listen();
      });

  void _select(VerificationStatus? filter) {
    if (filter == _filter) return;
    setState(() {
      _filter = filter;
      _limit = PageSizes.verifications;
      _records = null;
      _failed = false;
      _listen();
    });
  }

  void _loadMore() => setState(() {
        _limit += PageSizes.verifications;
        _listen();
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shown = _records ?? const <Verification>[];
    // A full page means there may be more.
    final more = !_loading && !_failed && shown.length >= _limit;
    String count(VerificationStatus s) => '${_counts?[s] ?? '…'}';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminHeader(text: l.adminVerificationsSubtitle),
              const SizedBox(height: 8),
              if (widget.services.verifications case final repository?) ...[
                _EnforcementSwitch(
                  services: widget.services,
                  repository: repository,
                  adminId: widget.adminId,
                ),
                const SizedBox(height: 8),
              ],
              SurfaceCard(
                color: context.palette.primarySoft,
                shadow: false,
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: context.palette.primaryText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l.adminVerificationNotice,
                          style: TextStyle(fontSize: 14, color: context.palette.textBody)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilterPills<VerificationStatus?>(
                selected: _filter,
                onSelected: _select,
                options: [
                  for (final s in VerificationStatus.values)
                    if (s != VerificationStatus.none) (s, '${verificationLabel(l, s)} (${count(s)})'),
                  (null, l.commonAll),
                ],
              ),
              const SizedBox(height: 12),
              if (_failed)
                ErrorState(title: l.adminVerificationsLoadFailed, retryLabel: l.commonTryAgain, onRetry: _retry)
              else if (shown.isEmpty && _loading)
                LoadingState(label: l.commonLoadingDots)
              else if (shown.isEmpty)
                EmptyState(icon: Icons.verified_user_outlined, title: l.adminNoVerifications)
              else
                for (final v in shown)
                  Padding(
                    key: ValueKey('${v.userId}:${v.status.value}'),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _VerificationCard(
                      services: widget.services,
                      adminId: widget.adminId,
                      record: v,
                    ),
                  ),
              if (more)
                Center(
                  child: SmallButton(
                    label: l.commonLoadMore,
                    onPressed: _loadMore,
                    background: AppColors.primary,
                    foreground: Colors.white,
                  ),
                )
              else if (_loading && shown.isNotEmpty)
                const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
            ],
          ),
        ),
      ],
    );
  }
}

/// Whether publishing, booking, messaging and reviewing need an approved account. Off until an
/// administrator turns it on; both directions ask first.
class _EnforcementSwitch extends StatefulWidget {
  const _EnforcementSwitch({required this.services, required this.repository, required this.adminId});

  final UniStayServices services;
  final VerificationRepository repository;
  final String adminId;

  @override
  State<_EnforcementSwitch> createState() => _EnforcementSwitchState();
}

class _EnforcementSwitchState extends State<_EnforcementSwitch> {
  late final Stream<bool> _enforced = widget.repository.watchEnforced();
  bool _busy = false;

  Future<void> _change(bool enforce) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      final confirmed = await showConfirmDialog(
        context,
        title: enforce ? l.adminEnforceOnTitle : l.adminEnforceOffTitle,
        message: enforce ? l.adminEnforceOnWarning : l.adminEnforceOffWarning,
        confirmLabel: enforce ? l.adminEnforceOnConfirm : l.adminEnforceOffConfirm,
        danger: enforce,
      );
      if (!confirmed) return;
      await widget.services.admin.setVerificationEnforced(enforce, adminId: widget.adminId);
      if (mounted) showToast(context, context.l10n.adminDecisionSaved);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminActionFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
        stream: _enforced,
        builder: (context, snapshot) {
          final l = context.l10n;
          final p = context.palette;
          final enforced = snapshot.data;
          return SurfaceCard(
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: enforced ?? false,
                // Not until the stored setting is known.
                onChanged: enforced == null || snapshot.hasError || _busy ? null : _change,
                title: Text(l.adminEnforceTitle,
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                subtitle: Text(
                  snapshot.hasError
                      ? l.adminEnforceLoadFailed
                      : enforced == null
                          ? l.commonLoadingDots
                          : enforced
                              ? l.adminEnforceOnBody
                              : l.adminEnforceOffBody,
                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                ),
              ),
            ),
          );
        },
      );
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.services, required this.adminId, required this.record});

  final UniStayServices services;
  final String adminId;
  final Verification record;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final muted = TextStyle(fontSize: 14, color: p.textSecondary);
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: record.fullName, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UserText(personNameText(l, record.fullName),
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                    Text(record.role.localized(l), style: muted),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                child: VerificationPill(record.status),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(l.adminSubmittedOn(dateText(l, record.submittedAt)), style: muted),
          if (record.reviewedAt > 0) Text(l.adminReviewedOn(dateText(l, record.reviewedAt)), style: muted),
          if (approvalEndText(l, record) case final text?) Text(text, style: muted),
          const SizedBox(height: 6),
          ReusedIdentityWarnings(services: services, adminId: adminId, userId: record.userId),
          VerificationDocuments(services: services, record: record),
          if (record.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(l.adminNoteShown(context.inSentence(record.note)), style: TextStyle(fontSize: 14, color: p.textBody)),
          ],
          const SizedBox(height: 12),
          DecisionButtons(services: services, adminId: adminId, current: record),
        ],
      ),
    );
  }
}
