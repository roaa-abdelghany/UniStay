import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';

String adminActionLabel(AppLocalizations l, AdminAction action) => switch (action) {
      AdminAction.verificationApproved => l.adminLogVerificationApproved,
      AdminAction.verificationResubmit => l.adminLogVerificationResubmit,
      AdminAction.verificationRejected => l.adminLogVerificationRejected,
      AdminAction.verificationRevoked => l.adminLogVerificationRevoked,
      AdminAction.verificationEnforced => l.adminLogVerificationEnforced,
      AdminAction.verificationNotEnforced => l.adminLogVerificationNotEnforced,
      AdminAction.userSuspended => l.adminLogUserSuspended,
      AdminAction.userRestored => l.adminLogUserRestored,
      AdminAction.listingFeatured => l.adminLogListingFeatured,
      AdminAction.listingUnfeatured => l.adminLogListingUnfeatured,
      AdminAction.listingDeleted => l.adminLogListingDeleted,
      AdminAction.listingInspected => l.adminLogListingInspected,
      AdminAction.listingInspectionRemoved => l.adminLogListingInspectionRemoved,
      AdminAction.bookingDeleted => l.adminLogBookingDeleted,
      AdminAction.reviewDeleted => l.adminLogReviewDeleted,
      AdminAction.reportResolved => l.adminLogReportResolved,
      AdminAction.messageDeleted => l.adminLogMessageDeleted,
      AdminAction.messageReportDismissed => l.adminLogMessageReportDismissed,
      AdminAction.reviewReportDismissed => l.adminLogReviewReportDismissed,
      AdminAction.bookingReportDismissed => l.adminLogBookingReportDismissed,
      AdminAction.unknown => l.adminLogUnknown,
    };

IconData _icon(AdminAction action) => switch (action) {
      AdminAction.verificationApproved ||
      AdminAction.verificationResubmit ||
      AdminAction.verificationRejected ||
      AdminAction.verificationRevoked ||
      AdminAction.verificationEnforced ||
      AdminAction.verificationNotEnforced =>
        Icons.verified_user_outlined,
      AdminAction.userSuspended => Icons.block,
      AdminAction.userRestored => Icons.restore,
      AdminAction.listingFeatured || AdminAction.listingUnfeatured => Icons.star_outline,
      AdminAction.listingInspected || AdminAction.listingInspectionRemoved => Icons.verified_outlined,
      AdminAction.listingDeleted ||
      AdminAction.bookingDeleted ||
      AdminAction.reviewDeleted ||
      AdminAction.messageDeleted =>
        Icons.delete_outline,
      AdminAction.reportResolved ||
      AdminAction.messageReportDismissed ||
      AdminAction.reviewReportDismissed ||
      AdminAction.bookingReportDismissed =>
        Icons.task_alt,
      AdminAction.unknown => Icons.history,
    };

/// The log entries of [stream] as cards.
class ActivityList extends StatelessWidget {
  const ActivityList({super.key, required this.stream, this.onRetry});

  final Stream<List<AdminLogEntry>> stream;

  /// Reads the log again, after it could not be read.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<AdminLogEntry>>(
        stream: stream,
        builder: (context, snapshot) {
          final l = context.l10n;
          final p = context.palette;
          if (snapshot.hasError) {
            return ErrorState(title: l.adminActivityLoadFailed, retryLabel: l.commonTryAgain, onRetry: onRetry);
          }
          final entries = snapshot.data;
          if (entries == null) return LoadingState(label: l.commonLoadingDots);
          if (entries.isEmpty) return Text(l.adminNoActivity, style: TextStyle(color: p.textSecondary));
          return Column(
            children: [
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SurfaceCard(
                    child: Row(
                      children: [
                        Icon(_icon(entry.action), size: 20, color: p.primaryText),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(adminActionLabel(l, entry.action),
                                  style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                              UserText(
                                entry.summary.isEmpty ? entry.targetId : entry.summary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, color: p.textBody),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Wraps where large text leaves it no room on one line.
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.35),
                          child: Text(
                            '${dateText(l, entry.createdAt)} ${timeText(l, entry.createdAt)}',
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 14, color: p.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.services});

  final UniStayServices services;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  late Stream<List<AdminLogEntry>> _log = widget.services.admin.watchLog(limit: 200);

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AdminBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminHeader(text: context.l10n.adminActivitySubtitle),
                const SizedBox(height: 12),
                ActivityList(
                  stream: _log,
                  onRetry: () => setState(() {
                    _log = widget.services.admin.watchLog(limit: 200);
                  }),
                ),
              ],
            ),
          ),
        ],
      );
}
