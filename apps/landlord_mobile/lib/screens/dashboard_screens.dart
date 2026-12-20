import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/landlord_state.dart';
import '../widgets/availability_dialog.dart';
import '../widgets/hidden_listing_mark.dart';
export 'booking_requests_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _seeding = false;

  Future<void> _seed() async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    setState(() => _seeding = true);
    try {
      context.services.actions.requireVerified();
      await context.services.actions.requireApproved(me.id);
      if (!mounted) return;
      await context.services.properties.seedSampleListings(me);
      if (mounted) showToast(context, context.l10n.landlordSamplesPublished);
    } on AppFailure catch (e) {
      if (mounted) {
        showToast(context, failureText(context.l10n, e), ToastType.error);
      }
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.landlordSamplesFailed, ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;
    final props = context.watch<LandlordPropertiesCubit>().state;
    final waiting = context.watch<LandlordPendingCubit>().state;
    final blockedPeople = context.watch<BlockedCubit>();
    final blocked = blockedPeople.ids;
    final today = isoDate(DateTime.now());
    final shown = waiting.items
        .where((b) => !blocked.contains(b.studentId) && !b.isExpired(today))
        .length;
    // Only a page is loaded, and who is blocked decides what counts.
    final pending =
        blockedPeople.state.loading ? '…' : liveCount(shown, waiting);
    final unread = context.watch<NotificationsCubit>().unread;
    final views = props.items.fold<int>(0, (s, x) => s + x.views);
    // The performance card lists the four most viewed (ties: most saved); the totals count every listing.
    final top = ([...props.items]..sort((a, b) {
            final byViews = b.views.compareTo(a.views);
            return byViews != 0
                ? byViews
                : b.favoritesCount.compareTo(a.favoritesCount);
          }))
        .take(4)
        .toList();
    final maxViews = top.fold<int>(1, (m, x) => x.views > m ? x.views : m);

    final l = context.l10n;
    // Listings that could not be read have no totals: "0" would say there is nothing.
    final failed = props.error != null && props.items.isEmpty;
    // A total counts up; one that is not known exactly is shown as it is.
    _Stat total(IconData icon, String label, int value) =>
        (icon: icon, label: label, value: failed ? null : value, text: '–');
    final exact = int.tryParse(pending);
    final ar = l.localeName.startsWith('ar');
    String t(String en, String arabic) => ar ? arabic : en;
    final bookingsState = context.watch<LandlordBookingsCubit>().state;
    final requests = [
      for (final b in bookingsState.items)
        if (!blocked.contains(b.studentId)) b,
    ];
    final occupied = props.items
        .where((x) => x.availability == AvailabilityStatus.fullyBooked)
        .length;
    // Students whose move-in the landlord accepted and whose stay has not ended.
    final seen = <String>{};
    final tenants = [
      for (final b in requests)
        if (b.kind == BookingKind.booking &&
            b.status == BookingStatus.accepted &&
            b.endDate.compareTo(today) >= 0 &&
            seen.add(b.studentId))
          b,
    ];
    // Requests (visits and move-ins) a month, for the last six months.
    final now = DateTime.now();
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)
    ];
    final perMonth = [
      for (final m in months)
        requests.where((b) {
          final d = DateTime.fromMillisecondsSinceEpoch(b.createdAt);
          return d.year == m.year && d.month == m.month;
        }).length,
    ];
    final accepted = [
      for (final m in months)
        requests.where((b) {
          final d = DateTime.fromMillisecondsSinceEpoch(b.createdAt);
          return b.status == BookingStatus.accepted &&
              d.year == m.year &&
              d.month == m.month;
        }).length,
    ];
    final recent = requests.take(5).toList();
    final firstName = (me?.name ?? '').trim().split(' ').first;

    Widget sectionTitle(String text,
            {String? action, VoidCallback? onAction}) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary)),
              ),
              if (action != null)
                TextButton(
                  onPressed: onAction,
                  child: Text(action,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        );

    return Scaffold(
      backgroundColor: p.background,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, MediaQuery.of(context).padding.top + 12, 16, 28),
        children: [
          // The mark of the app, then the owner and the two actions.
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: UniStayLogo(size: LogoSize.sm),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              GestureDetector(
                onTap: () => context.go(SharedRoutes.profile),
                child: InitialsAvatar(
                    name: me?.name ?? '', url: me?.avatarUrl, size: 50),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UserText(
                      t('Hello, $firstName', 'أهلاً، $firstName'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary),
                    ),
                    Text(t('Property owner', 'مالك عقار'),
                        style: TextStyle(fontSize: 13, color: p.textSecondary)),
                  ],
                ),
              ),
              CircleIconBtn(
                key: const Key('addPropertyShortcut'),
                icon: Icons.add_rounded,
                size: 42,
                iconSize: 22,
                background: AppColors.primary,
                foreground: Colors.white,
                tooltip: l.landlordAddProperty,
                onPressed: () => context.push(LandlordRoutes.newProperty),
              ),
              const SizedBox(width: 8),
              CircleIconBtn(
                icon: Icons.notifications_none_rounded,
                size: 42,
                iconSize: 22,
                background: p.surface,
                foreground: p.textPrimary,
                badge: unread,
                tooltip: l.notificationsTitle,
                onPressed: () => context.push(SharedRoutes.notifications),
              ),
            ],
          ),
          sectionTitle(t('Property summary', 'ملخص العقارات')),
          // Two to a row, as tall as their content needs: large text makes a label wrap.
          for (var i = 0; i < 4; i += 2) ...[
            if (i > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: [
                      _StatCard(
                          stat: total(Icons.apartment_rounded,
                              l.landlordStatTotalListings, props.items.length)),
                      _StatCard(
                        stat: (
                          icon: Icons.assignment_outlined,
                          label: l.landlordStatPendingRequests,
                          value: exact,
                          text: pending,
                        ),
                      ),
                    ][i ~/ 2],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: [
                      _StatCard(
                        stat: (
                          icon: Icons.key_rounded,
                          label: t('Occupied listings', 'عقارات مكتملة'),
                          value: null,
                          text:
                              failed ? '–' : '$occupied/${props.items.length}',
                        ),
                      ),
                      _StatCard(
                          stat: total(Icons.visibility_outlined,
                              l.landlordStatPropertyViews, views)),
                    ][i ~/ 2],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          _AgendaCard(waiting: pending, waitingCount: exact),
          sectionTitle(t('Requests by month', 'الطلبات حسب الشهر')),
          SurfaceCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: _MonthlyBars(
                months: months, requests: perMonth, accepted: accepted, ar: ar),
          ),
          if (tenants.isNotEmpty) ...[
            sectionTitle(t('Current tenants', 'المستأجرون الحاليون')),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: tenants.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (_, i) {
                  final b = tenants[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        context.push(LandlordRoutes.student(b.studentId)),
                    child: SizedBox(
                      width: 74,
                      child: Column(
                        children: [
                          InitialsAvatar(name: b.studentName, size: 54),
                          const SizedBox(height: 6),
                          UserText(b.studentName.split(' ').first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: p.textPrimary)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          sectionTitle(
            t('Recent activity', 'آخر النشاطات'),
            action: recent.isEmpty ? null : t('View all', 'عرض الكل'),
            onAction: () => context.go(LandlordRoutes.requests),
          ),
          if (recent.isEmpty)
            SurfaceCard(
              shadow: false,
              padding: const EdgeInsets.all(18),
              child: Text(
                t('Visit and move-in requests from students will show up here.',
                    'طلبات المعاينة والحجز من الطلاب هتظهر هنا.'),
                style: TextStyle(color: p.textSecondary),
              ),
            )
          else
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, b) in recent.indexed) ...[
                    if (i > 0) Divider(height: 1, color: p.border),
                    _ActivityRow(booking: b),
                  ],
                ],
              ),
            ),
          sectionTitle(
            t('Your properties', 'عقاراتك'),
            action: props.items.isEmpty ? null : l.landlordManageAll,
            onAction: () => context.go(LandlordRoutes.properties),
          ),
          if (props.loading && props.items.isEmpty)
            LoadingState(label: l.commonLoadingDots)
          else if (failed)
            ErrorState(
              boxed: false,
              title: l.landlordPropertiesLoadFailed,
              retryLabel: l.commonRetry,
              onRetry: context.read<LandlordPropertiesCubit>().retry,
            )
          else if (props.items.isEmpty)
            SurfaceCard(
              shadow: false,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Text(l.landlordNoListingsHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.textSecondary)),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    label: l.landlordAddProperty,
                    icon: Icons.add_rounded,
                    fontSize: 14,
                    onPressed: () => context.push(LandlordRoutes.newProperty),
                  ),
                  // Sample data is for development and the emulators only.
                  if (kDebugMode ||
                      const bool.fromEnvironment('USE_EMULATORS')) ...[
                    const SizedBox(height: 12),
                    SmallButton(
                      label: _seeding
                          ? l.commonLoadingDots
                          : l.landlordLoadSampleListings,
                      icon: Icons.dataset_outlined,
                      onPressed: _seeding ? null : _seed,
                      background: p.primarySoft,
                      foreground: p.primaryText,
                    ),
                  ],
                ],
              ),
            )
          else
            SizedBox(
              // Grows with the text size, so the card's lines are not cut.
              height: MediaQuery.textScalerOf(context)
                  .clamp(minScaleFactor: 1.0, maxScaleFactor: 2.0)
                  .scale(216),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: props.items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _PropertyTile(listing: props.items[i]),
              ),
            ),
          sectionTitle(t('Listing performance', 'أداء العقارات')),
          SurfaceCard(
            shadow: false,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (top.isEmpty)
                  // Listings that could not be read are already explained above: no "no listings" claim here.
                  (failed
                      ? const SizedBox.shrink()
                      : Text(l.landlordNoListingsHint,
                          style: TextStyle(color: p.textSecondary)))
                else
                  for (final x in top)
                    _PerformanceRow(listing: x, maxViews: maxViews),
                if (top.isNotEmpty)
                  Center(
                    child: TextButton(
                      onPressed: () => context.push(LandlordRoutes.analytics),
                      child: Text(l.analyticsViewAll,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: p.primaryText)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Requests a month: a bar for all of them, with the accepted ones inside it.
class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars(
      {required this.months,
      required this.requests,
      required this.accepted,
      required this.ar});

  final List<DateTime> months;
  final List<int> requests;
  final List<int> accepted;
  final bool ar;

  static const _en = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  static const _ar = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر'
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final most = requests.fold<int>(1, (m, x) => x > m ? x : m);
    const chart = 110.0;
    return Column(
      children: [
        SizedBox(
          height: chart + 34,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < months.length; i++)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('${requests[i]}',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: p.textSecondary)),
                      const SizedBox(height: 4),
                      Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Container(
                            width: 26,
                            height: (requests[i] / most * chart)
                                .clamp(4, chart)
                                .toDouble(),
                            decoration: BoxDecoration(
                              color: AppColors.blue200.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          Container(
                            width: 26,
                            height: (accepted[i] / most * chart)
                                .clamp(0, chart)
                                .toDouble(),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.brightBlue,
                                  AppColors.primary
                                ],
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text((ar ? _ar : _en)[months[i].month - 1],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: p.textMuted)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 6,
          children: [
            _Dot(
                color: AppColors.blue200,
                label: ar ? 'كل الطلبات' : 'All requests'),
            _Dot(color: AppColors.primary, label: ar ? 'المقبولة' : 'Accepted'),
          ],
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                style: TextStyle(
                    fontSize: 12, color: context.palette.textSecondary)),
          ),
        ],
      );
}

/// One request in the recent activity.
class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ar = l.localeName.startsWith('ar');
    final b = booking;
    final what = b.isVisit
        ? (ar
            ? 'طلب معاينة من ${b.studentName}'
            : 'Visit request from ${b.studentName}')
        : (ar
            ? 'طلب حجز من ${b.studentName}'
            : 'Booking request from ${b.studentName}');
    final tint = switch (b.status) {
      BookingStatus.pending => AppColors.amber600,
      BookingStatus.accepted => AppColors.emerald600,
      BookingStatus.rejected || BookingStatus.cancelled => AppColors.rose600,
    };
    return InkWell(
      onTap: () => context.go(LandlordRoutes.requests),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(
                  b.isVisit
                      ? Icons.directions_walk_rounded
                      : Icons.event_available_rounded,
                  color: tint,
                  size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserText(what,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary)),
                  UserText(b.propertyTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(b.status.localized(l),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tint)),
                  if (b.createdAt > 0)
                    Text(messageTimeText(l, b.createdAt),
                        style: TextStyle(fontSize: 11, color: p.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A listing as a small card on the dashboard: opens its overview.
class _PropertyTile extends StatelessWidget {
  const _PropertyTile({required this.listing});

  final Property listing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final full = listing.availability == AvailabilityStatus.fullyBooked;
    return SizedBox(
      width: 170,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        onTap: () => context.push(LandlordRoutes.overview(listing.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(16)),
                  child: listing.photos.isEmpty
                      ? Container(
                          height: 100,
                          width: double.infinity,
                          color: p.primarySoft,
                          child: Icon(Icons.apartment_rounded,
                              color: p.primaryText, size: 36),
                        )
                      : NetImage(
                          url: listing.photos.first,
                          width: 170,
                          height: 100,
                          radius: 0),
                ),
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: full ? AppColors.rose600 : AppColors.emerald600,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(listing.availability.localized(l),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserText(listing.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary)),
                  const SizedBox(height: 2),
                  Text(formatEgp(listing.monthlyRent),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: p.primaryText)),
                  const SizedBox(height: 2),
                  // Wraps under large text, where the two figures no longer fit one line of the narrow card.
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.visibility_outlined,
                            size: 13, color: p.textMuted),
                        const SizedBox(width: 3),
                        Text('${listing.views}',
                            style: TextStyle(fontSize: 11, color: p.textMuted)),
                      ]),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.favorite_border_rounded,
                            size: 13, color: p.textMuted),
                        const SizedBox(width: 3),
                        Text('${listing.favoritesCount}',
                            style: TextStyle(fontSize: 11, color: p.textMuted)),
                      ]),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is coming up: the accepted visits and move-ins of today and the next week, and how many
/// requests wait for an answer. Each entry opens its request.
class _AgendaCard extends StatelessWidget {
  const _AgendaCard({required this.waiting, required this.waitingCount});

  /// The count of requests waiting, as shown ('…' while it is not known).
  final String waiting;
  final int? waitingCount;

  /// The most entries shown; the rest are one tap away on the requests page.
  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final state = context.watch<LandlordAgendaCubit>().state;
    final now = DateTime.now();
    final today = isoDate(now);
    final tomorrow = isoDate(DateTime(now.year, now.month, now.day, 12).add(const Duration(days: 1)));
    final blocked = context.watch<BlockedCubit>().ids;
    final days = agendaFor(
      state.items.where((b) => !blocked.contains(b.studentId)),
      today: today,
    );
    final entries = [
      for (final d in days)
        for (final b in d.items) (day: d.date, booking: b),
    ];
    String dayLabel(String iso) =>
        iso == today ? l.commonToday : (iso == tomorrow ? l.agendaTomorrow : isoDateText(l, iso));
    final failed = state.error != null && state.items.isEmpty;

    return SurfaceCard(
      key: const Key('agenda-card'),
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_available_outlined, size: 16, color: p.primaryText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(l.agendaTitle,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
              ),
            ],
          ),
          if ((waitingCount ?? 1) > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(l.agendaWaiting(waiting),
                      key: const Key('agenda-waiting'),
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.dangerText)),
                ),
                TextButton(
                  key: const Key('agenda-review'),
                  onPressed: () => context.go(LandlordRoutes.requests),
                  child: Text(l.agendaReview),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (failed)
            LoadFailedRow(message: l.requestsLoadFailed, onRetry: context.read<LandlordAgendaCubit>().retry)
          else if (state.loading && state.items.isEmpty)
            LoadingState(label: l.commonLoadingDots)
          else if (entries.isEmpty)
            Text(l.agendaEmpty, key: const Key('agenda-empty'), style: TextStyle(fontSize: 14, color: p.textSecondary))
          else ...[
            for (final (i, e) in entries.take(_shown).indexed) ...[
              if (i == 0 || entries[i - 1].day != e.day)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 2),
                  child: Text(dayLabel(e.day),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.textSecondary)),
                ),
              _AgendaRow(booking: e.booking),
            ],
            if (entries.length > _shown)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('agenda-more'),
                  onPressed: () => context.go(LandlordRoutes.requests),
                  child: Text(l.agendaMore('${entries.length - _shown}')),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final b = booking;
    final what = b.isVisit ? l.agendaVisit : l.agendaMoveIn;
    final who = b.studentName.trim().isEmpty ? '' : personNameText(l, b.studentName);
    return InkWell(
      key: ValueKey('agenda-${b.id}'),
      onTap: () => context.go(LandlordRoutes.requests, extra: RequestsTarget(b.kind, focus: b)),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(b.isVisit ? timeSlotLabel(l, b.timeSlot) : l.agendaMoveIn,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  UserText(who.isEmpty ? what : l.agendaItem(who, what),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: p.textPrimary)),
                  UserText(b.propertyTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}


/// One listing on the performance card. It opens the listing's analytics.
class _PerformanceRow extends StatelessWidget {
  const _PerformanceRow({required this.listing, required this.maxViews});

  final Property listing;

  /// The views of the card's most viewed listing, at least 1.
  final int maxViews;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: context.l10n.analyticsOpen,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => context.push(LandlordRoutes.analyticsOf(listing.id)),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, box) => Row(
                          children: [
                            Expanded(
                              child: UserText(listing.title,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary)),
                            ),
                            // Large numbers wrap rather than push the title off a narrow screen.
                            ConstrainedBox(
                              constraints:
                                  BoxConstraints(maxWidth: box.maxWidth * 0.7),
                              child: Text(
                                  context.l10n.landlordViewsFavorites(
                                      '${listing.views}',
                                      '${listing.favoritesCount}'),
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                      fontSize: 14, color: p.textSecondary)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value:
                              (listing.views / maxViews).clamp(0, 1).toDouble(),
                          minHeight: 8,
                          backgroundColor: p.chip,
                          color: AppColors.primary,
                        ),
                      ),
                      HiddenListingMark(
                          listing: listing,
                          padding: const EdgeInsets.only(top: 6)),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                // Mirrors itself in right-to-left layouts.
                Icon(Icons.chevron_right_rounded, size: 18, color: p.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the dashboard's totals: [value] when it is known exactly, otherwise [text].
typedef _Stat = ({IconData icon, String label, int? value, String text});

class _StatCard extends StatelessWidget {
  const _StatCard({required this.stat});

  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(
        fontSize: 20, fontWeight: FontWeight.w800, color: p.textPrimary);
    final value = stat.value;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 118),
      child: SurfaceCard(
        padding: const EdgeInsets.all(14),
        // The number and its name are read out together.
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(12)),
                child: Icon(stat.icon, size: 16, color: p.primaryText),
              ),
              const SizedBox(height: 8),
              // A number, left to right in either language: the plus of "N+" stays after it.
              if (value == null)
                Text(stat.text, textDirection: TextDirection.ltr, style: style)
              else
                CountUpText(value: value, format: formatNumber, style: style),
              Text(stat.label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: p.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class MyPropertiesScreen extends StatelessWidget {
  const MyPropertiesScreen({super.key});

  /// Marks a listing full, or asks how many beds are free before marking it available: an available
  /// listing has a free bed (a move-in can only be accepted into one), and the landlord knows how many.
  Future<void> _toggleAvailability(BuildContext context, Property prop) async {
    if (prop.availability == AvailabilityStatus.fullyBooked) {
      final choice = await showAvailabilityDialog(context, prop, markingAvailable: true);
      if (choice == null || !context.mounted) return;
      return _save(context, prop, choice);
    }
    return _write(context, prop, AvailabilityStatus.fullyBooked);
  }

  /// The "beds and dates" editor: no free bed means fully booked, any free bed means available.
  Future<void> _editAvailability(BuildContext context, Property prop) async {
    final choice = await showAvailabilityDialog(context, prop);
    if (choice == null || !context.mounted) return;
    return _save(context, prop, choice);
  }

  Future<void> _save(BuildContext context, Property prop, AvailabilityChoice choice) => _write(
        context,
        prop,
        choice.beds <= 0 ? AvailabilityStatus.fullyBooked : AvailabilityStatus.available,
        beds: choice.beds,
        from: () => choice.from,
      );

  Future<void> _write(BuildContext context, Property prop, AvailabilityStatus next,
      {int? beds, String? Function()? from}) async {
    try {
      await context.services.actions
          .setAvailability(prop.landlordId, prop.id, next, availableBeds: beds, availableFrom: from);
      if (context.mounted) showToast(context, context.l10n.landlordPropertyUpdated);
    } on AppFailure catch (e) {
      if (context.mounted) {
        showToast(context, failureText(context.l10n, e), ToastType.error);
      }
    } catch (_) {
      if (context.mounted) {
        showToast(
            context, context.l10n.landlordUpdateListingFailed, ToastType.error);
      }
    }
  }

  /// Pausing asks first (students lose sight of the listing); resuming does not.
  Future<void> _togglePause(BuildContext context, Property prop) async {
    final l = context.l10n;
    final pausing = !prop.pausedByOwner;
    if (pausing) {
      final ok = await showConfirmDialog(
        context,
        title: l.landlordPauseTitle,
        message: l.landlordPauseMessage(context.inSentence(prop.title)),
        confirmLabel: l.landlordPause,
      );
      if (!ok || !context.mounted) return;
    }
    try {
      await context.services.actions.setPaused(prop.landlordId, prop.id, pausing);
      if (context.mounted) showToast(context, pausing ? l.landlordPausedToast : l.landlordResumedToast);
    } on AppFailure catch (e) {
      if (context.mounted) showToast(context, failureText(l, e), ToastType.error);
    } catch (_) {
      if (context.mounted) showToast(context, l.landlordUpdateListingFailed, ToastType.error);
    }
  }

  /// A listing with reviews stays: says why, and offers to mark it full instead.
  Future<void> _explainReviewed(BuildContext context, Property prop) async {
    final l = context.l10n;
    if (prop.availability == AvailabilityStatus.fullyBooked) {
      showToast(context, l.landlordDeleteReviewedFull, ToastType.info);
      return;
    }
    final markFull = await showConfirmDialog(
      context,
      title: l.landlordDeleteReviewedTitle,
      message: l.landlordDeleteReviewedMessage(context.inSentence(prop.title)),
      confirmLabel: l.landlordMarkFull,
    );
    if (markFull && context.mounted) await _toggleAvailability(context, prop);
  }

  Future<void> _delete(BuildContext context, Property prop) async {
    if (!prop.ownerMayDelete) return _explainReviewed(context, prop);
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.landlordDeleteListingTitle,
      message: l.landlordDeleteListingMessage(context.inSentence(prop.title)),
      confirmLabel: l.commonDelete,
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await context.services.properties.delete(prop);
      if (context.mounted) {
        showToast(context, context.l10n.landlordListingDeleted, ToastType.info);
      }
    } catch (_) {
      if (context.mounted) {
        showToast(
            context, context.l10n.landlordDeleteListingFailed, ToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final live = context.watch<LandlordPropertiesCubit>().state;
    // The requests loaded so far, to count each listing's. The waiting ones have their own pages.
    final requests = context.watch<LandlordBookingsCubit>().state;
    final waiting = context.watch<LandlordPendingCubit>().state;
    final requestIds = <String, Set<String>>{};
    for (final b in [...requests.items, ...waiting.items]) {
      requestIds.putIfAbsent(b.propertyId, () => {}).add(b.id);
    }
    final failed = live.error != null && live.items.isEmpty;

    return Scaffold(
      backgroundColor: p.background,
      appBar: TitleHeader(
        // A list that could not be read has no count.
        title: failed
            ? l.landlordMyProperties
            : l.landlordMyPropertiesTitle('${live.items.length}'),
        trailing: SmallButton(
          label: l.commonAdd,
          icon: Icons.add_rounded,
          onPressed: () => context.push(LandlordRoutes.newProperty),
          background: AppColors.primary,
          foreground: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
      ),
      body: live.loading && live.items.isEmpty
          ? LoadingState(label: l.commonLoadingDots)
          : failed
              ? PageState(
                  child: ErrorState(
                    title: l.landlordPropertiesLoadFailed,
                    retryLabel: l.commonRetry,
                    onRetry: context.read<LandlordPropertiesCubit>().retry,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (live.error != null)
                      LoadFailedRow(
                          message: l.landlordPropertiesLoadFailed,
                          onRetry:
                              context.read<LandlordPropertiesCubit>().retry),
                    if (live.items.isEmpty)
                      EmptyState(
                        icon: Icons.apartment_rounded,
                        title: l.landlordNoPropertiesTitle,
                        subtitle: l.landlordNoPropertiesSubtitle,
                        actionLabel: l.landlordAddProperty,
                        onAction: () =>
                            context.push(LandlordRoutes.newProperty),
                      ),
                    for (final prop in live.items) ...[
                      _card(context, prop,
                          requests: liveCount(
                              requestIds[prop.id]?.length ?? 0, requests)),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
    );
  }

  /// A listing with its views and requests. Delete sits in the menu, away from the everyday buttons.
  Widget _card(BuildContext context, Property prop,
      {required String requests}) {
    final p = context.palette;
    final l = context.l10n;
    Widget figure(IconData icon, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: p.textSecondary),
            const SizedBox(width: 4),
            Flexible(
                child: Text(text,
                    style: TextStyle(fontSize: 14, color: p.textBody))),
          ],
        );
    return SurfaceCard(
      key: ValueKey('listing-${prop.id}'),
      // The card opens the listing's overview; its buttons keep their own actions.
      onTap: () => context.push(LandlordRoutes.overview(prop.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NetImage(url: prop.coverPhoto, width: 80, height: 80, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UserText(prop.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary)),
                    Text(universityLabel(l, prop.university),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.textSecondary)),
                    const SizedBox(height: 4),
                    Text(l.priceMonthShort(formatEgp(prop.monthlyRent)),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: p.primaryText)),
                    const SizedBox(height: 4),
                    AvailabilityBadge(
                        status: prop.availability,
                        label: prop.availability.localized(l)),
                    if (prop.inspection case final mark?)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InspectedBadge(label: inspectedText(l, mark)),
                      ),
                    if (prop.pausedByOwner)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Pill(
                          key: ValueKey('paused-${prop.id}'),
                          label: l.landlordPausedBadge,
                          icon: Icons.pause_circle_outline_rounded,
                          background: p.chip,
                          foreground: p.textBody,
                        ),
                      ),
                    HiddenListingMark(
                        listing: prop, padding: const EdgeInsets.only(top: 4)),
                  ],
                ),
              ),
              PopupMenuButton<void>(
                key: ValueKey('menu-${prop.id}'),
                tooltip: l.landlordMoreActions(prop.title),
                icon: Icon(Icons.more_vert_rounded, color: p.textSecondary),
                itemBuilder: (_) => [
                  PopupMenuItem<void>(
                    key: ValueKey('beds-${prop.id}'),
                    onTap: () => _editAvailability(context, prop),
                    child: Row(
                      children: [
                        Icon(Icons.bed_outlined, size: 20, color: p.textBody),
                        const SizedBox(width: 10),
                        Flexible(child: Text(l.landlordAvailabilityEdit)),
                      ],
                    ),
                  ),
                  PopupMenuItem<void>(
                    key: ValueKey('pause-${prop.id}'),
                    onTap: () => _togglePause(context, prop),
                    child: Row(
                      children: [
                        Icon(prop.pausedByOwner ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded,
                            size: 20, color: p.textBody),
                        const SizedBox(width: 10),
                        Flexible(child: Text(prop.pausedByOwner ? l.landlordResume : l.landlordPause)),
                      ],
                    ),
                  ),
                  PopupMenuItem<void>(
                    onTap: () => _delete(context, prop),
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded,
                            size: 20, color: p.dangerText),
                        const SizedBox(width: 10),
                        Flexible(
                            child: Text(l.commonDelete,
                                style: TextStyle(color: p.dangerText))),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              figure(Icons.visibility_outlined,
                  l.landlordCardViews(formatNumber(prop.views))),
              figure(
                  Icons.assignment_outlined, l.landlordCardRequests(requests)),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: p.border),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: SmallButton(
                  label: prop.availability == AvailabilityStatus.fullyBooked
                      ? l.landlordMarkAvailable
                      : l.landlordMarkFull,
                  expand: true,
                  fontSize: 14,
                  onPressed: () => _toggleAvailability(context, prop),
                  background: p.chip,
                  foreground: p.textBody,
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                label: l.commonEdit,
                fontSize: 14,
                onPressed: () =>
                    context.push(LandlordRoutes.editProperty(prop.id)),
                background: p.primarySoft,
                foreground: p.primaryText,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
