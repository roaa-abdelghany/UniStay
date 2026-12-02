import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';
import '../widgets/reused_identity.dart';
import '../widgets/verification_documents.dart';

/// One account: profile, verification decision, suspension and activity. Pops `true` when
/// anything was changed.
class UserDetailDialog extends StatefulWidget {
  const UserDetailDialog({super.key, required this.services, required this.adminId, required this.user});

  final UniStayServices services;
  final String adminId;
  final AdminUser user;

  @override
  State<UserDetailDialog> createState() => _UserDetailDialogState();
}

class _UserDetailDialogState extends State<UserDetailDialog> {
  late Verification? _verification = widget.user.verification;
  late Suspension? _suspension = widget.user.suspension;
  late Future<UserActivity> _activity = widget.services.admin.activityFor(widget.user);

  /// A landlord's listings, followed live: whether each is hidden from students changes a moment
  /// after a suspension or an approval does.
  late final Stream<List<Property>>? _listings =
      _profile.role == UserRole.landlord ? widget.services.properties.watchByLandlord(_profile.id) : null;
  bool _changed = false;
  bool _busy = false;

  UserProfile get _profile => widget.user.profile;

  Verification get _record =>
      _verification ??
      Verification(
        userId: _profile.id,
        role: _profile.role,
        status: VerificationStatus.none,
        fullName: _profile.name,
      );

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
      await widget.services.admin
          .suspend(_profile.id, reason: reason, adminId: widget.adminId, summary: _profile.name);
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
      await widget.services.admin.restore(_profile.id, adminId: widget.adminId, summary: _profile.name);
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
      if (mounted) showToast(context, context.l10n.adminActionFailed, ToastType.error);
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
                  InitialsAvatar(name: _profile.name, url: _profile.avatarUrl, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        UserText(personNameText(l, _profile.name),
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.textPrimary)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            NeutralPill(_profile.role.localized(l)),
                            VerificationPill(_record.status),
                            if (_suspension != null) DangerPill(l.adminSuspended),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), tooltip: l.adminClose, onPressed: _close),
                ],
              ),
              const SizedBox(height: 16),
              InfoRow(label: l.adminEmailLabel, value: _profile.email),
              InfoRow(label: l.adminUserPhone, value: context.inSentence(orMissing(_profile.phone))),
              InfoRow(label: l.adminUserUniversity, value: universityLabel(l, _profile.university)),
              if (_profile.role == UserRole.student)
                InfoRow(
                    label: l.adminUserBudget,
                    value: _profile.hasBudget ? formatEgp(_profile.budget) : l.commonNotSet),
              InfoRow(label: l.adminUserLanguage, value: _profile.language.toUpperCase()),
              SectionTitle(l.adminSectionVerification),
              ReusedIdentityWarnings(
                services: widget.services,
                adminId: widget.adminId,
                userId: _profile.id,
                onChanged: () => _changed = true,
              ),
              if (approvalEndText(l, _record) case final text?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(text, style: TextStyle(color: p.textBody)),
                ),
              if (_record.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l.adminNoteShown(context.inSentence(_record.note)), style: TextStyle(color: p.textBody)),
                ),
              if (_record.documents.isNotEmpty ||
                  _record.documentsDeletedBy(DateTime.now().millisecondsSinceEpoch))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: VerificationDocuments(services: widget.services, record: _record),
                ),
              DecisionButtons(
                key: ValueKey(_record.status),
                services: widget.services,
                adminId: widget.adminId,
                current: _record,
                onSaved: (v) => setState(() {
                  _verification = v;
                  _changed = true;
                }),
              ),
              SectionTitle(l.adminSuspend),
              if (isSelf)
                Text(l.adminCannotSuspendSelf, style: TextStyle(color: p.textSecondary))
              else ...[
                if (_suspension != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l.adminNoteShown(context.inSentence(_suspension!.reason)), style: TextStyle(color: p.textBody)),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l.adminSuspendEffect, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SmallButton(
                    label: _suspension == null ? l.adminSuspend : l.adminRestore,
                    onPressed: _busy ? null : (_suspension == null ? _suspend : _restore),
                    background: _suspension == null ? AppColors.rose600 : AppColors.primary,
                    foreground: Colors.white,
                  ),
                ),
              ],
              _activitySections(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _activitySections() => FutureBuilder<UserActivity>(
        future: _activity,
        builder: (context, snapshot) {
          final l = context.l10n;
          final p = context.palette;
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final a = snapshot.data;
          if (snapshot.hasError || a == null) {
            return Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ErrorState(
                title: l.adminUserActivityFailed,
                retryLabel: l.commonTryAgain,
                onRetry: () => setState(() {
                  _activity = widget.services.admin.activityFor(widget.user);
                }),
              ),
            );
          }
          // [marked] are the positions of the lines of listings hidden from students.
          Widget section(String title, List<String> lines, {Set<int> marked = const {}}) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle('$title (${lines.length})'),
                  if (lines.isEmpty) Text(l.adminNothingHere, style: TextStyle(color: p.textSecondary)),
                  for (final (i, line) in lines.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(line, style: TextStyle(fontSize: 14, color: p.textBody)),
                          if (marked.contains(i))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: DangerPill(l.listingHiddenFromStudents),
                            ),
                        ],
                      ),
                    ),
                ],
              );
          final landlord = _profile.role == UserRole.landlord;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (landlord)
                StreamBuilder<List<Property>>(
                  stream: _listings,
                  builder: (context, live) {
                    // Until the live list arrives, and if it cannot, what was read on opening.
                    final listings = live.data ?? a.listings;
                    return section(
                      l.adminSectionListings,
                      [
                        for (final x in listings)
                          '${context.inSentence(x.title)} · ${formatEgp(x.monthlyRent)} · ${x.availability.localized(l)}',
                      ],
                      marked: {
                        for (final (i, x) in listings.indexed)
                          if (x.hidden) i,
                      },
                    );
                  },
                ),
              section(l.adminSectionBookings, [
                for (final b in a.bookings)
                  '${context.inSentence(b.propertyTitle)} · ${isoDateText(l, b.date)} · ${b.status.localized(l)}',
              ]),
              if (landlord)
                section(l.adminSectionReports, [
                  for (final r in a.reports)
                    '${context.inSentence(r.propertyTitle)} · ${reportReasonLabel(l, r.reason)} · '
                        '${r.isOpen ? l.adminStatusOpen : l.adminStatusResolved}',
                ])
              else
                section(l.adminSectionReviews, [
                  for (final r in a.reviews)
                    '${formatRating(r.rating.toDouble())} / 5 · ${context.inSentence(r.comment)}',
                ]),
            ],
          );
        },
      );
}
