import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';

/// One review as students and the listing's owner read it, with "Report" for anyone but its author.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review});
  final Review review;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(
                name: personNameText(context.l10n, review.userName),
                url: review.userAvatarUrl,
                size: 36,
                background: AppColors.primary,
                foreground: Colors.white,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A wrap, so a long name or the badge in Arabic moves to the next line instead of hiding the other.
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        UserText(personNameText(context.l10n, review.userName),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                        if (review.verifiedStudent)
                          Pill(
                            label: context.l10n.profileVerifiedStudent,
                            icon: Icons.verified_rounded,
                            background: AppColors.emerald100,
                            foreground: AppColors.emerald700,
                            fontSize: 12,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          ),
                      ],
                    ),
                    Text(dateText(context.l10n, review.createdAt), style: TextStyle(fontSize: 12, color: p.textMuted)),
                  ],
                ),
              ),
              StarRow(rating: review.rating, size: 12),
            ],
          ),
          const SizedBox(height: 8),
          UserText(review.comment, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
          if (me != null && me.id != review.userId)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => _report(context, me),
                icon: const Icon(Icons.flag_outlined, size: 14),
                label: Text(context.l10n.reviewReport),
                style: TextButton.styleFrom(
                  foregroundColor: p.textSecondary,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Asks why the review is reported, then files the report.
  Future<void> _report(BuildContext context, UserProfile me) async {
    final l = context.l10n;
    final actions = context.services.actions;
    final reason = await showModalCard<String>(
      context,
      title: l.reviewReportTitle,
      builder: (sheet) => Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final r in Catalog.reviewReportReasons)
              ListTile(
                title: Text(reportReasonLabel(sheet.l10n, r)),
                onTap: () => Navigator.of(sheet).pop(r),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !context.mounted) return;
    try {
      await actions.reportReview(me, review, reason);
      if (context.mounted) showToast(context, l.reviewReportSubmitted);
    } on AppFailure catch (e) {
      if (context.mounted) showToast(context, failureText(l, e), ToastType.error);
    } catch (_) {
      if (context.mounted) showToast(context, l.reportSubmitFailed, ToastType.error);
    }
  }
}
