import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';
import 'listings.dart' show ListingDetails;

/// What a report is about.
enum _Kind { listing, message, review, booking }

/// Reports of one kind at a time, open or closed, newest first. Listing reports: Resolve closes one;
/// Remove listing deletes the listing and closes it. Message reports: Delete message removes the
/// message and closes the report; Dismiss keeps the message. Review reports: Delete review removes
/// the review and closes the report; Dismiss keeps the review. Request reports: Remove request
/// deletes the booking or visit request and closes the report; Dismiss keeps it.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _busy = <String>{};
  var _kind = _Kind.listing;
  var _showResolved = false;

  /// Titles of the listings of review reports, and names of the people who filed review and request
  /// reports or were reported by the latter, by id; each is looked up once. A missing entry shows the id.
  final _titles = <String, String>{};
  final _names = <String, String>{};
  final _asked = <String>{};

  Future<void> _log(AdminAction action, String targetId, [String summary = '']) =>
      logAction(widget.services, widget.adminId, action, targetId, summary);

  Future<void> _once(String key, Future<void> Function() read) async {
    if (!_asked.add(key)) return;
    try {
      await read();
      if (mounted) setState(() {});
    } catch (_) {
      // The id is shown instead.
    }
  }

  Future<void> _lookUpName(String userId) => _once('user $userId', () async {
        final profile = await widget.services.users.watchProfile(userId).first;
        // No profile: the account was deleted, shown as an empty name.
        _names[userId] = profile?.name ?? '';
      });

  Future<void> _lookUp(ReviewReport report) async {
    await Future.wait([
      _once('listing ${report.propertyId}', () async {
        final listing = await widget.services.properties.getById(report.propertyId);
        if (listing != null) _titles[report.propertyId] = listing.title;
      }),
      _lookUpName(report.reporterId),
    ]);
  }

  Future<void> _viewListing(Report report) async {
    Property? property;
    try {
      property = await widget.services.properties.getById(report.propertyId);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminActionFailed, ToastType.error);
      return;
    }
    if (!mounted) return;
    final live = property;
    if (live == null) {
      showToast(context, context.l10n.adminListingGone, ToastType.info);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: UserText(live.title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${dialog.inSentence(live.address)} · ${dialog.inSentence(live.landlordName)}'),
                ListingDetails(property: live, services: widget.services),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: Text(dialog.l10n.adminClose)),
        ],
      ),
    );
  }

  Future<void> _resolve(Report report) async {
    setState(() => _busy.add(report.id));
    try {
      await widget.services.reports.resolve(report.id);
      await _log(AdminAction.reportResolved, report.id, report.propertyTitle);
      if (mounted) showToast(context, context.l10n.adminReportResolved);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReportResolveFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  Future<void> _removeListing(Report report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      // Load the live listing first so the admin confirms what is actually being deleted.
      final property = await widget.services.properties.getById(report.propertyId);
      if (!mounted) return;
      if (property == null) {
        await widget.services.reports.resolve(report.id);
        if (mounted) showToast(context, context.l10n.adminListingAlreadyRemoved);
        return;
      }
      final titleChanged = property.title != report.propertyTitle;
      final confirmed = await showConfirmDialog(
        context,
        title: context.l10n.adminRemoveListingTitle,
        message: titleChanged
            ? context.l10n.adminRemoveListingMessageRetitled(
                context.inSentence(property.title),
                context.inSentence(property.address),
                context.inSentence(property.landlordName),
                context.inSentence(report.propertyTitle))
            : context.l10n.adminRemoveListingMessage(context.inSentence(property.title),
                context.inSentence(property.address), context.inSentence(property.landlordName)),
        confirmLabel: context.l10n.adminRemoveListingButton,
        danger: true,
      );
      if (!confirmed || !mounted) return;
      await widget.services.properties.delete(property);
      await widget.services.reports.resolve(report.id);
      await _log(AdminAction.listingDeleted, property.id, property.title);
      if (mounted) showToast(context, context.l10n.adminListingRemovedAndResolved);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminRemoveListingFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  /// Deletes the reported message for both people, then closes the report.
  Future<void> _deleteMessage(MessageReport report) async {
    if (_busy.contains(report.id)) return;
    final l = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l.adminMessageDelete,
      message: l.adminMessageDeleteMessage,
      confirmLabel: l.adminMessageDelete,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(report.id));
    try {
      await widget.services.chat.deleteMessage(report.messageId);
      await widget.services.reports.resolveMessage(report.id);
      await _log(AdminAction.messageDeleted, report.messageId, report.text);
      if (mounted) showToast(context, l.adminMessageDeleted);
    } catch (_) {
      if (mounted) showToast(context, l.adminMessageDeleteFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  Future<void> _dismissMessage(MessageReport report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      await widget.services.reports.dismissMessage(report.id);
      await _log(AdminAction.messageReportDismissed, report.id, report.text);
      if (mounted) showToast(context, context.l10n.adminReportDismissed);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReportDismissFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  /// Deletes the reported review, which corrects the listing's rating, then closes the report. A
  /// review that is gone, or replaced by its author's next one, only has its report closed.
  Future<void> _deleteReview(ReviewReport report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      // Load the live review first: the admin confirms, and the rating loses, what is stored now.
      final review = await widget.services.reviews.find(report.reviewId);
      if (!mounted) return;
      if (review == null || !report.isAbout(review)) {
        await widget.services.reports.resolveReview(report.id);
        if (mounted) showToast(context, context.l10n.adminReviewReportGone, ToastType.info);
        return;
      }
      final confirmed = await showConfirmDialog(
        context,
        title: context.l10n.adminDeleteReviewTitle,
        message: context.l10n.adminReviewReportDeleteMessage,
        confirmLabel: context.l10n.adminReviewReportDelete,
        danger: true,
      );
      if (!confirmed || !mounted) return;
      final deleted = await widget.services.reviews.delete(review);
      if (deleted) {
        await _log(AdminAction.reviewDeleted, review.id, _titles[review.propertyId] ?? review.userName);
      }
      await widget.services.reports.resolveReview(report.id);
      if (mounted) {
        showToast(context, deleted ? context.l10n.adminReviewReportDeleted : context.l10n.adminReviewReportGone,
            deleted ? ToastType.success : ToastType.info);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReviewDeleteFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  Future<void> _dismissReview(ReviewReport report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      await widget.services.reports.resolveReview(report.id);
      // The review's id: with the reporter's added, the report's can be longer than the log takes.
      await _log(AdminAction.reviewReportDismissed, report.reviewId, report.text);
      if (mounted) showToast(context, context.l10n.adminReportDismissed);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReportDismissFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  /// Removes the reported request for both people, then closes the report. A request that is
  /// already gone only has its report closed.
  Future<void> _deleteBooking(BookingReport report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      // Load the live request first: that is what is removed.
      final booking = await widget.services.bookings.watchById(report.bookingId).first;
      if (!mounted) return;
      if (booking == null) {
        await widget.services.reports.resolveBooking(report.id);
        if (mounted) showToast(context, context.l10n.adminBookingReportGone, ToastType.info);
        return;
      }
      final confirmed = await showConfirmDialog(
        context,
        title: context.l10n.adminBookingReportDelete,
        message: context.l10n.adminBookingReportDeleteMessage,
        confirmLabel: context.l10n.adminBookingReportDelete,
        danger: true,
      );
      if (!confirmed || !mounted) return;
      // Logged with the deletion, in one write.
      await widget.services.admin.deleteBooking(booking, adminId: widget.adminId);
      await widget.services.reports.resolveBooking(report.id);
      if (mounted) showToast(context, context.l10n.adminBookingReportDeleted);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminBookingDeleteFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  Future<void> _dismissBooking(BookingReport report) async {
    if (_busy.contains(report.id)) return;
    setState(() => _busy.add(report.id));
    try {
      await widget.services.reports.dismissBooking(report.id);
      await _log(AdminAction.bookingReportDismissed, report.bookingId, report.propertyTitle);
      if (mounted) showToast(context, context.l10n.adminReportDismissed);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReportDismissFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(report.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (kind, label) in [
                (_Kind.listing, l.adminListingReports),
                (_Kind.message, l.adminMessageReports),
                (_Kind.review, l.adminReviewReports),
                (_Kind.booking, l.adminBookingReports),
              ])
                ChoicePill(label: label, selected: _kind == kind, onTap: () => setState(() => _kind = kind)),
            ],
          ),
        ),
        Expanded(child: _list(context)),
      ],
    );
  }

  Widget _list(BuildContext context) {
    final l = context.l10n;
    final reports = widget.services.reports;
    final filter = FilterPills<bool>(
      selected: _showResolved,
      onSelected: (v) => setState(() => _showResolved = v),
      options: [(false, l.adminStatusOpen), (true, l.adminStatusResolved)],
    );
    // A new list, from its first page, for each kind and filter.
    final key = ValueKey((_kind, _showResolved));
    return switch (_kind) {
      _Kind.listing => _ReportList<Report>(
          key: key,
          watch: (limit) => _showResolved ? reports.watchResolved() : reports.watchOpen(limit: limit),
          paged: !_showResolved,
          filter: filter,
          emptyTitle: l.adminNoReports,
          tile: (report) => _ReportTile(
            report: report,
            busy: _busy.contains(report.id),
            onResolve: () => _resolve(report),
            onRemoveListing: () => _removeListing(report),
            onView: () => _viewListing(report),
          ),
        ),
      _Kind.message => _ReportList<MessageReport>(
          key: key,
          watch: (limit) =>
              _showResolved ? reports.watchClosedMessages() : reports.watchOpenMessages(limit: limit),
          paged: !_showResolved,
          filter: filter,
          emptyTitle: l.adminNoMessageReports,
          tile: (report) => _MessageReportTile(
            report: report,
            busy: _busy.contains(report.id),
            onDelete: () => _deleteMessage(report),
            onDismiss: () => _dismissMessage(report),
          ),
        ),
      _Kind.review => _ReportList<ReviewReport>(
          key: key,
          watch: (limit) =>
              _showResolved ? reports.watchResolvedReviews() : reports.watchOpenReviews(limit: limit),
          paged: !_showResolved,
          filter: filter,
          emptyTitle: l.adminNoReviewReports,
          tile: (report) {
            _lookUp(report);
            final name = _names[report.reporterId];
            return _ReviewReportTile(
              report: report,
              listing: _titles[report.propertyId] ?? l.adminListingId(report.propertyId),
              reporter: name == null ? report.reporterId : personNameText(l, name),
              busy: _busy.contains(report.id),
              onDelete: () => _deleteReview(report),
              onDismiss: () => _dismissReview(report),
            );
          },
        ),
      _Kind.booking => _ReportList<BookingReport>(
          key: key,
          watch: (limit) =>
              _showResolved ? reports.watchClosedBookings() : reports.watchOpenBookings(limit: limit),
          paged: !_showResolved,
          filter: filter,
          emptyTitle: l.adminNoBookingReports,
          tile: (report) {
            _lookUpName(report.reporterId);
            _lookUpName(report.reportedId);
            String named(String id) {
              final name = _names[id];
              return name == null ? id : personNameText(l, name);
            }

            return _BookingReportTile(
              report: report,
              reporter: named(report.reporterId),
              reported: named(report.reportedId),
              busy: _busy.contains(report.id),
              onDelete: () => _deleteBooking(report),
              onDismiss: () => _dismissBooking(report),
            );
          },
        ),
    };
  }
}

/// The reports one query gives, under [filter]. A [paged] list that is full offers the next page,
/// so every report it counts can be reached.
class _ReportList<T> extends StatefulWidget {
  const _ReportList({
    super.key,
    required this.watch,
    required this.paged,
    required this.filter,
    required this.emptyTitle,
    required this.tile,
  });

  /// The newest reports, at most `limit` of them when [paged].
  final Stream<List<T>> Function(int limit) watch;
  final bool paged;
  final Widget filter;
  final String emptyTitle;
  final Widget Function(T report) tile;

  @override
  State<_ReportList<T>> createState() => _ReportListState<T>();
}

class _ReportListState<T> extends State<_ReportList<T>> {
  var _limit = PageSizes.reports;
  late Stream<List<T>> _reports = widget.watch(_limit);

  void _loadMore() => setState(() {
        _limit += PageSizes.reports;
        _reports = widget.watch(_limit);
      });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<T>>(
        stream: _reports,
        builder: (context, snapshot) {
          final reports = snapshot.data;
          final failed = snapshot.hasError;
          if (!failed && reports == null) return LoadingState(label: context.l10n.commonLoadingDots);
          final shown = failed ? <T>[] : reports!;
          // A full result means there may be older ones.
          final more = widget.paged && shown.length >= _limit;
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: shown.length + 1 + (more ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == 0) {
                return AdminBody(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        widget.filter,
                        if (failed)
                          ErrorState(
                            title: context.l10n.adminReportsLoadFailed,
                            retryLabel: context.l10n.commonTryAgain,
                            onRetry: () => setState(() {
                              _reports = widget.watch(_limit);
                            }),
                          )
                        else if (shown.isEmpty)
                          EmptyState(icon: Icons.flag_outlined, title: widget.emptyTitle),
                      ],
                    ),
                  ),
                );
              }
              if (i == shown.length + 1) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: SmallButton(
                      label: context.l10n.commonLoadMore,
                      onPressed: _loadMore,
                      background: AppColors.primary,
                      foreground: Colors.white,
                    ),
                  ),
                );
              }
              return AdminBody(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: widget.tile(shown[i - 1]),
                ),
              );
            },
          );
        },
      );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);

  /// `open`, `resolved` or `dismissed`.
  final String status;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Pill(
      label: switch (status) {
        'open' => l.adminStatusOpen,
        'dismissed' => l.adminStatusDismissed,
        _ => l.adminStatusResolved,
      },
      background: status == 'open' ? AppColors.rose600 : AppColors.slate800,
      foreground: Colors.white,
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.report,
    required this.busy,
    required this.onResolve,
    required this.onRemoveListing,
    required this.onView,
  });

  final Report report;
  final bool busy;
  final VoidCallback onResolve;
  final VoidCallback onRemoveListing;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  reportReasonLabel(context.l10n, report.reason),
                  style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
                ),
              ),
              _StatusPill(report.status),
            ],
          ),
          const SizedBox(height: 4),
          UserText(report.propertyTitle, style: TextStyle(color: p.textBody)),
          const SizedBox(height: 2),
          Text(
            context.l10n.adminReportedOn(dateText(context.l10n, report.createdAt)),
            style: TextStyle(fontSize: 14, color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SmallButton(
                label: context.l10n.adminViewListing,
                onPressed: onView,
                background: p.chip,
                foreground: p.textPrimary,
              ),
              if (report.isOpen) ...[
                SmallButton(
                  label: context.l10n.adminResolve,
                  onPressed: busy ? null : onResolve,
                  background: AppColors.primary,
                  foreground: Colors.white,
                ),
                SmallButton(
                  label: context.l10n.adminRemoveListingButton,
                  onPressed: busy ? null : onRemoveListing,
                  background: AppColors.rose600,
                  foreground: Colors.white,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The text that was reported, as it was stored then.
class _Quote extends StatelessWidget {
  const _Quote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
      child: UserText('"$text"', style: TextStyle(fontSize: 14, color: p.textBody)),
    );
  }
}

class _MessageReportTile extends StatelessWidget {
  const _MessageReportTile({
    required this.report,
    required this.busy,
    required this.onDelete,
    required this.onDismiss,
  });

  final MessageReport report;
  final bool busy;
  final VoidCallback onDelete;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final open = report.status == 'open';
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Quote(report.text),
          const SizedBox(height: 8),
          Text(
            l.adminMessageReportMeta(dateText(l, report.createdAt), reportReasonLabel(l, report.reason)),
            style: TextStyle(fontSize: 14, color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          if (!open)
            _StatusPill(report.status)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SmallButton(
                  label: l.adminMessageDelete,
                  onPressed: busy ? null : onDelete,
                  background: AppColors.rose600,
                  foreground: Colors.white,
                ),
                SmallButton(
                  label: l.adminReportDismiss,
                  onPressed: busy ? null : onDismiss,
                  background: AppColors.primary,
                  foreground: Colors.white,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReviewReportTile extends StatelessWidget {
  const _ReviewReportTile({
    required this.report,
    required this.listing,
    required this.reporter,
    required this.busy,
    required this.onDelete,
    required this.onDismiss,
  });

  final ReviewReport report;

  /// The listing's title and the reporter's name, as far as they are known.
  final String listing;
  final String reporter;
  final bool busy;
  final VoidCallback onDelete;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Quote(report.text),
          const SizedBox(height: 8),
          UserText(listing, style: TextStyle(color: p.textBody)),
          const SizedBox(height: 2),
          Text(l.adminReportedBy(context.inSentence(reporter)),
              style: TextStyle(fontSize: 14, color: p.textSecondary)),
          const SizedBox(height: 2),
          Text(
            l.adminReviewReportMeta(dateText(l, report.createdAt), reportReasonLabel(l, report.reason)),
            style: TextStyle(fontSize: 14, color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          if (!report.isOpen)
            _StatusPill(report.status)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SmallButton(
                  label: l.adminReviewReportDelete,
                  onPressed: busy ? null : onDelete,
                  background: AppColors.rose600,
                  foreground: Colors.white,
                ),
                SmallButton(
                  label: l.adminReportDismiss,
                  onPressed: busy ? null : onDismiss,
                  background: AppColors.primary,
                  foreground: Colors.white,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BookingReportTile extends StatelessWidget {
  const _BookingReportTile({
    required this.report,
    required this.reporter,
    required this.reported,
    required this.busy,
    required this.onDelete,
    required this.onDismiss,
  });

  final BookingReport report;

  /// The two parties' names, as far as they are known.
  final String reporter;
  final String reported;
  final bool busy;
  final VoidCallback onDelete;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final muted = TextStyle(fontSize: 14, color: p.textSecondary);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reportReasonLabel(l, report.reason),
            style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
          ),
          const SizedBox(height: 4),
          UserText(report.propertyTitle, style: TextStyle(color: p.textBody)),
          const SizedBox(height: 8),
          if (report.text.isEmpty) Text(l.adminBookingReportNoNotes, style: muted) else _Quote(report.text),
          const SizedBox(height: 8),
          Text(l.adminReportedBy(context.inSentence(reporter)), style: muted),
          const SizedBox(height: 2),
          Text(l.adminReportedAccount(context.inSentence(reported)), style: muted),
          const SizedBox(height: 2),
          Text(l.adminReportedOn(dateText(l, report.createdAt)), style: muted),
          const SizedBox(height: 12),
          if (!report.isOpen)
            _StatusPill(report.status)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SmallButton(
                  label: l.adminBookingReportDelete,
                  onPressed: busy ? null : onDelete,
                  background: AppColors.rose600,
                  foreground: Colors.white,
                ),
                SmallButton(
                  label: l.adminReportDismiss,
                  onPressed: busy ? null : onDismiss,
                  background: AppColors.primary,
                  foreground: Colors.white,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
