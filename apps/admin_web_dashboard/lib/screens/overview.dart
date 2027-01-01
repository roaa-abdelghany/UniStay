import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../sections.dart';
import '../widgets/admin_ui.dart';

/// Platform totals and breakdowns returned by the own-backend admin stats endpoint.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen(
      {super.key, required this.services, required this.onOpen});

  final UniStayServices services;

  /// Opens another section of the dashboard.
  final ValueChanged<AdminSection> onOpen;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late Future<AdminOverviewStats> _stats =
      widget.services.admin.overviewStats();

  void _refresh() {
    setState(() {
      _stats = widget.services.admin.overviewStats();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminOverviewStats>(
        future: _stats,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return LoadingState(label: context.l10n.commonLoadingDots);
          }
          final stats = snapshot.data;
          if (snapshot.hasError || stats == null) {
            return PageState(
              child: ErrorState(
                title: context.l10n.adminTotalsFailed,
                retryLabel: context.l10n.commonTryAgain,
                onRetry: _refresh,
              ),
            );
          }
          final l = context.l10n;
          final tiles = <(String, int, IconData, AdminSection?)>[
            (
              l.adminStatUsers,
              stats.users,
              Icons.people_outline,
              AdminSection.users
            ),
            (
              l.adminStatListings,
              stats.listings,
              Icons.apartment_outlined,
              AdminSection.listings
            ),
            (
              l.adminStatBookings,
              stats.bookings,
              Icons.event_note_outlined,
              null
            ),
            (
              l.adminStatOpenReports,
              stats.openReports,
              Icons.flag_outlined,
              null
            ),
            if (stats.openTickets != null)
              (
                l.adminOpenSupportTickets,
                stats.openTickets!,
                Icons.support_agent_outlined,
                null
              ),
            if (stats.answeredTickets != null)
              (
                l.adminAnsweredSupportTickets,
                stats.answeredTickets!,
                Icons.mark_chat_read_outlined,
                null
              ),
            (
              l.adminSuspendedAccounts,
              stats.suspended,
              Icons.block,
              AdminSection.users
            ),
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
                        IconButton(
                            icon: const Icon(Icons.refresh),
                            tooltip: l.commonRefresh,
                            onPressed: _refresh),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ResponsiveGrid(
                      minWidth: 190,
                      children: [
                        for (final (label, value, icon, section) in tiles)
                          KpiTile(
                            label: label,
                            value: value,
                            icon: icon,
                            onTap: section == null
                                ? null
                                : () => widget.onOpen(section),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ResponsiveGrid(
                      minWidth: 320,
                      children: [
                        BarCard(
                          title: l.adminChartRoles,
                          rows: [
                            (l.adminFilterStudents, stats.students),
                            (l.adminFilterLandlords, stats.landlords),
                            (l.adminFilterAdministrators, stats.admins),
                          ],
                        ),
                        BarCard(
                          title: l.adminChartBookings,
                          rows: [
                            for (final status in BookingStatus.values)
                              (
                                status.localized(l),
                                stats.bookingsByStatus[status] ?? 0
                              ),
                          ],
                        ),
                        BarCard(
                          title: l.adminChartListingModeration,
                          rows: [
                            (l.adminHiddenListings, stats.hiddenListings),
                            (l.adminPausedListings, stats.pausedListings),
                            (l.adminFeaturedListings, stats.featuredListings),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
}
