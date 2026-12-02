import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../sections.dart';
import '../widgets/admin_ui.dart';
import 'activity.dart';

/// Platform totals, what is waiting for an administrator, breakdown charts and recent actions.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key, required this.services, required this.onOpen});

  final UniStayServices services;

  /// Opens another section of the dashboard.
  final ValueChanged<AdminSection> onOpen;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late Future<AdminCounts> _counts = widget.services.admin.counts();
  late Future<AdminBreakdown> _breakdown = widget.services.admin.breakdown();
  late Stream<List<AdminLogEntry>> _log = widget.services.admin.watchLog(limit: 6);

  void _refresh() => setState(() {
        _counts = widget.services.admin.counts();
        _breakdown = widget.services.admin.breakdown();
      });

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminCounts>(
        future: _counts,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return LoadingState(label: context.l10n.commonLoadingDots);
          }
          final c = snapshot.data;
          if (snapshot.hasError || c == null) {
            return PageState(
              child: ErrorState(
                title: context.l10n.adminTotalsFailed,
                retryLabel: context.l10n.commonTryAgain,
                onRetry: _refresh,
              ),
            );
          }
          final l = context.l10n;
          final tiles = [
            (l.adminStatUsers, c.users, Icons.people_outline, AdminSection.users),
            (l.adminStatListings, c.properties, Icons.apartment_outlined, AdminSection.listings),
            (l.adminStatBookings, c.bookings, Icons.event_note_outlined, AdminSection.bookings),
            (l.adminStatReviews, c.reviews, Icons.rate_review_outlined, AdminSection.reviews),
            (l.adminStatOpenReports, c.openReports, Icons.flag_outlined, AdminSection.reports),
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AdminBody(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AdminHeader(
                      title: l.adminPlatformTotals,
                      text: l.adminOverviewSubtitle,
                      actions: [
                        IconButton(icon: const Icon(Icons.refresh), tooltip: l.commonRefresh, onPressed: _refresh),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ResponsiveGrid(
                      minWidth: 190,
                      children: [
                        for (final (label, value, icon, section) in tiles)
                          KpiTile(label: label, value: value, icon: icon, onTap: () => widget.onOpen(section)),
                      ],
                    ),
                    _details(),
                    SectionTitle(l.adminRecentActivity),
                    ActivityList(
                      stream: _log,
                      onRetry: () => setState(() {
                        _log = widget.services.admin.watchLog(limit: 6);
                      }),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );

  Widget _details() => FutureBuilder<AdminBreakdown>(
        future: _breakdown,
        builder: (context, snapshot) {
          final l = context.l10n;
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final b = snapshot.data;
          if (snapshot.hasError || b == null) {
            return Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ErrorState(title: l.adminBreakdownFailed, retryLabel: l.commonTryAgain, onRetry: _refresh),
            );
          }
          final waiting = [
            (l.adminPendingVerifications, b.pendingVerifications, Icons.verified_user_outlined,
                AdminSection.verifications),
            (l.adminOpenListingReports, b.openListingReports, Icons.flag_outlined, AdminSection.reports),
            (l.adminOpenMessageReports, b.openMessageReports, Icons.mark_chat_unread_outlined, AdminSection.reports),
            (l.adminOpenReviewReports, b.openReviewReports, Icons.rate_review_outlined, AdminSection.reports),
            (l.adminOpenBookingReports, b.openBookingReports, Icons.event_busy_outlined, AdminSection.reports),
            (l.adminSuspendedAccounts, b.suspended, Icons.block, AdminSection.users),
          ].where((w) => w.$2 > 0).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(l.adminAttention),
              if (waiting.isEmpty)
                Text(l.adminAllClear, style: TextStyle(color: context.palette.textSecondary))
              else
                ResponsiveGrid(
                  children: [
                    for (final (label, value, icon, section) in waiting)
                      KpiTile(label: label, value: value, icon: icon, onTap: () => widget.onOpen(section)),
                  ],
                ),
              const SizedBox(height: 16),
              ResponsiveGrid(
                minWidth: 320,
                children: [
                  BarCard(
                    title: l.adminChartBookings,
                    rows: [for (final s in BookingStatus.values) (s.localized(l), b.bookingsByStatus[s] ?? 0)],
                  ),
                  BarCard(
                    title: l.adminChartAvailability,
                    rows: [
                      for (final a in AvailabilityStatus.values) (a.localized(l), b.listingsByAvailability[a] ?? 0),
                    ],
                    footer: l.adminFeaturedCount(formatNumber(b.featuredListings)),
                  ),
                  BarCard(
                    title: l.adminChartRoles,
                    rows: [(l.adminFilterStudents, b.students), (l.adminFilterLandlords, b.landlords)],
                  ),
                  BarCard(
                    title: l.adminChartUniversities,
                    rows: [
                      for (final e in b.listingsByUniversity.entries) (universityLabel(l, e.key), e.value),
                    ]..sort((x, y) => y.$2.compareTo(x.$2)),
                  ),
                ],
              ),
            ],
          );
        },
      );
}
