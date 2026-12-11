import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// The widest the page content grows on large screens.
const adminMaxWidth = 1180.0;

/// Records an action made through another repository. Logging never blocks or undoes the action.
Future<void> logAction(
  UniStayServices services,
  String adminId,
  AdminAction action,
  String targetId, [
  String summary = '',
]) async {
  try {
    await services.admin.log(AdminLogEntry(
      adminId: adminId,
      action: action,
      targetId: targetId,
      summary: summary,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
  } catch (_) {
    // The action itself succeeded; a missing log entry is not worth an error to the admin.
  }
}

/// Centers page content and keeps it readable on wide screens.
class AdminBody extends StatelessWidget {
  const AdminBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: adminMaxWidth), child: child),
      );
}

/// A page's subtitle with optional actions at the end.
class AdminHeader extends StatelessWidget {
  const AdminHeader({super.key, required this.text, this.actions = const [], this.title});

  final String? title;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Text(title!, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.textPrimary)),
              if (title != null) const SizedBox(height: 2),
              Text(text, style: TextStyle(fontSize: 14, color: p.textSecondary)),
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

/// A row of single-choice filter pills.
class FilterPills<T> extends StatelessWidget {
  const FilterPills({super.key, required this.options, required this.selected, required this.onSelected});

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in options)
            ChoicePill(label: label, selected: value == selected, onTap: () => onSelected(value)),
        ],
      );
}

class AdminSearchField extends StatelessWidget {
  const AdminSearchField({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) =>
      UniTextField(hint: hint, prefixIcon: Icons.search, onChanged: onChanged, dense: true);
}

/// True when every word of [query] appears in one of [fields].
bool matchesQuery(String query, Iterable<String> fields) {
  final haystack = fields.join(' ').toLowerCase();
  return query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(haystack.contains);
}

/// One headline number.
class KpiTile extends StatelessWidget {
  const KpiTile({super.key, required this.label, required this.value, required this.icon, this.onTap});

  final String label;
  final int value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: p.primaryText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                CountUpText(
                    value: value,
                    format: formatNumber,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.textPrimary)),
                Text(label, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lays [children] out in equal-width columns, as many as fit at [minWidth].
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minWidth = 220, this.spacing = 12});

  final List<Widget> children;
  final double minWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final fit = ((constraints.maxWidth + spacing) / (minWidth + spacing)).floor();
          final columns = fit.clamp(1, children.isEmpty ? 1 : children.length);
          final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [for (final child in children) SizedBox(width: width, child: child)],
          );
        },
      );
}

/// Horizontal bars comparing counts of one measure. Every bar carries its number.
class BarCard extends StatelessWidget {
  const BarCard({super.key, required this.title, required this.rows, this.footer});

  final String title;
  final List<(String, int)> rows;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final max = rows.fold<int>(0, (m, r) => r.$2 > m ? r.$2 : m);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
          const SizedBox(height: 12),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: p.textBody))),
                      Text(formatNumber(value),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: max == 0 ? 0 : value / max),
                      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        backgroundColor: p.chip,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (footer != null) Text(footer!, style: TextStyle(fontSize: 14, color: p.textSecondary)),
        ],
      ),
    );
  }
}

/// A label and its value on one line.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(label, style: TextStyle(fontSize: 14, color: p.textSecondary))),
          Expanded(child: SelectableText(value, style: TextStyle(fontSize: 14, color: p.textBody))),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.palette.textPrimary)),
      );
}

// ---------------------------------------------------------------- statuses

String verificationLabel(AppLocalizations l, VerificationStatus status) => switch (status) {
      VerificationStatus.none => l.adminVerificationNone,
      VerificationStatus.pending => l.adminVerificationPending,
      VerificationStatus.approved => l.adminVerificationApproved,
      VerificationStatus.resubmit => l.adminVerificationResubmit,
      VerificationStatus.rejected => l.adminVerificationRejected,
      VerificationStatus.revoked => l.adminVerificationRevoked,
      VerificationStatus.expired => l.adminVerificationExpired,
    };

/// The button label that leads to [status].
String decisionLabel(AppLocalizations l, VerificationStatus status) => switch (status) {
      VerificationStatus.approved => l.adminApprove,
      VerificationStatus.resubmit => l.adminAskResubmit,
      VerificationStatus.rejected => l.adminReject,
      VerificationStatus.revoked => l.adminRevoke,
      VerificationStatus.none ||
      VerificationStatus.pending ||
      VerificationStatus.expired =>
        verificationLabel(l, status),
    };

class VerificationPill extends StatelessWidget {
  const VerificationPill(this.status, {super.key});

  final VerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (background, foreground) = switch (status) {
      VerificationStatus.approved => (AppColors.primary, Colors.white),
      VerificationStatus.pending || VerificationStatus.resubmit => (p.primarySoft, p.primaryText),
      VerificationStatus.rejected ||
      VerificationStatus.revoked ||
      VerificationStatus.expired =>
        (p.dangerSoft, p.dangerText),
      VerificationStatus.none => (p.chip, p.textSecondary),
    };
    return Pill(label: verificationLabel(context.l10n, status), background: background, foreground: foreground);
  }
}

class NeutralPill extends StatelessWidget {
  const NeutralPill(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) =>
      Pill(label: label, background: context.palette.chip, foreground: context.palette.textBody);
}

class DangerPill extends StatelessWidget {
  const DangerPill(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Pill(label: label, background: AppColors.rose600, foreground: Colors.white);
}

/// "Approval ends …" or "Approval ended …" for an approval, expired or not, that was given an end;
/// null for any other record.
String? approvalEndText(AppLocalizations l, Verification record) {
  final end = record.expiresAt;
  final approval =
      record.status == VerificationStatus.approved || record.status == VerificationStatus.expired;
  if (!approval || end == 0) return null;
  final date = cairoDateText(l, end);
  return end > DateTime.now().millisecondsSinceEpoch ? l.adminApprovalEnds(date) : l.adminApprovalEnded(date);
}

// ---------------------------------------------------------------- dialogs

/// Asks for a written reason. Returns null when the admin cancels. With [required], an empty
/// answer is refused.
Future<String?> askForReason(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String fieldLabel,
  String? message,
  bool required = true,
  bool danger = false,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: title,
        confirmLabel: confirmLabel,
        fieldLabel: fieldLabel,
        message: message,
        required: required,
        danger: danger,
      ),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.confirmLabel,
    required this.fieldLabel,
    required this.message,
    required this.required,
    required this.danger,
  });

  final String title;
  final String confirmLabel;
  final String fieldLabel;
  final String? message;
  final bool required;
  final bool danger;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _controller.text.trim();
    if (widget.required && text.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.textPrimary)),
              if (widget.message != null) ...[
                const SizedBox(height: 8),
                Text(widget.message!, style: TextStyle(fontSize: 14, color: p.textBody)),
              ],
              const SizedBox(height: 12),
              UniTextField(
                controller: _controller,
                label: widget.fieldLabel,
                minLines: 2,
                maxLines: 4,
                maxLength: Suspension.maxReasonLength,
              ),
              if (_missing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(context.l10n.adminReasonRequired,
                      style: TextStyle(fontSize: 14, color: p.dangerText)),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.l10n.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  SmallButton(
                    label: widget.confirmLabel,
                    onPressed: _confirm,
                    background: widget.danger ? AppColors.rose600 : AppColors.primary,
                    foreground: Colors.white,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The buttons for the decisions open from a verification status. Asks for a note where one is
/// needed, saves, and calls [onSaved].
class DecisionButtons extends StatefulWidget {
  const DecisionButtons({
    super.key,
    required this.services,
    required this.adminId,
    required this.current,
    this.onSaved,
  });

  final UniStayServices services;
  final String adminId;

  /// The record as it stands; status `none` when nothing was submitted.
  final Verification current;
  final ValueChanged<Verification>? onSaved;

  @override
  State<DecisionButtons> createState() => _DecisionButtonsState();
}

class _DecisionButtonsState extends State<DecisionButtons> {
  bool _busy = false;

  Future<void> _decide(VerificationStatus next) async {
    final l = context.l10n;
    var note = '';
    if (next.needsNote) {
      final answer = await askForReason(
        context,
        title: decisionLabel(l, next),
        confirmLabel: decisionLabel(l, next),
        fieldLabel: l.adminNoteLabel,
        danger: next != VerificationStatus.resubmit,
      );
      if (answer == null) return;
      note = answer;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = widget.current;
    final decided = Verification(
      userId: current.userId,
      role: current.role,
      status: next,
      fullName: current.fullName,
      documents: current.documents,
      note: note,
      submittedAt: current.submittedAt == 0 ? now : current.submittedAt,
      reviewedAt: now,
      reviewedBy: widget.adminId,
      // A student's approval ends on a 1 October; a landlord's does not end.
      expiresAt: next == VerificationStatus.approved
          ? Verification.approvalEnd(current.role, DateTime.fromMillisecondsSinceEpoch(now))
          : 0,
    );
    try {
      await widget.services.admin.setVerification(decided, adminId: widget.adminId);
      if (!mounted) return;
      showToast(context, context.l10n.adminDecisionSaved);
      widget.onSaved?.call(decided);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminActionFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final next in widget.current.status.decisions)
            SmallButton(
              label: decisionLabel(context.l10n, next),
              onPressed: _busy ? null : () => _decide(next),
              background: next == VerificationStatus.approved
                  ? AppColors.primary
                  : next == VerificationStatus.resubmit
                      ? context.palette.chip
                      : AppColors.rose600,
              foreground: next == VerificationStatus.resubmit ? context.palette.textPrimary : Colors.white,
            ),
        ],
      );
}
