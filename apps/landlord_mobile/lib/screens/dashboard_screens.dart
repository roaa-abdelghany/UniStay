import 'dart:async';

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
import '../widgets/reject_dialog.dart';
import '../widgets/hidden_listing_mark.dart';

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
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.landlordSamplesFailed, ToastType.error);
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
    final shown =
        waiting.items.where((b) => !blocked.contains(b.studentId) && !b.isExpired(today)).length;
    // Only a page is loaded, and who is blocked decides what counts.
    final pending = blockedPeople.state.loading ? '…' : liveCount(shown, waiting);
    final unread = context.watch<NotificationsCubit>().unread;
    final views = props.items.fold<int>(0, (s, x) => s + x.views);
    final favs = props.items.fold<int>(0, (s, x) => s + x.favoritesCount);
    // The performance card lists the four most viewed (ties: most saved); the totals count every listing.
    final top = ([...props.items]
          ..sort((a, b) {
            final byViews = b.views.compareTo(a.views);
            return byViews != 0 ? byViews : b.favoritesCount.compareTo(a.favoritesCount);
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
    final stats = <_Stat>[
      total(Icons.apartment_rounded, l.landlordStatTotalListings, props.items.length),
      total(Icons.visibility_outlined, l.landlordStatPropertyViews, views),
      total(Icons.favorite_border_rounded, l.landlordStatTotalFavorites, favs),
      (icon: Icons.assignment_outlined, label: l.landlordStatPendingRequests, value: exact, text: pending),
    ];

    return Scaffold(
      backgroundColor: p.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 24, 20, 52),
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Shrinks where very large text leaves it no room.
                        const Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: UniStayLogo(size: LogoSize.sm, inverted: true),
                          ),
                        ),
                        CircleIconBtn(
                          icon: Icons.notifications_none_rounded,
                          size: 34,
                          iconSize: 16,
                          background: Colors.white.withValues(alpha: 0.15),
                          foreground: Colors.white,
                          badge: unread,
                          tooltip: context.l10n.notificationsTitle,
                          onPressed: () => context.push(SharedRoutes.notifications),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(context.l10n.landlordDashboardTitle,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(context.l10n.landlordWelcomeBack(context.inSentence(me?.name ?? '')),
                        style: const TextStyle(color: Colors.white, fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
          Transform.translate(
            offset: const Offset(0, -20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // Two to a row, as tall as their content needs: large text makes a label wrap.
              child: Column(
                children: [
                  for (var i = 0; i < stats.length; i += 2) ...[
                    if (i > 0) const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _StatCard(stat: stats[i])),
                          const SizedBox(width: 12),
                          Expanded(child: _StatCard(stat: stats[i + 1])),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              children: [
                PrimaryButton(
                  label: context.l10n.landlordAddProperty,
                  icon: Icons.add_rounded,
                  fontSize: 14,
                  onPressed: () => context.push(LandlordRoutes.newProperty),
                ),
                const SizedBox(height: 12),
                _AgendaCard(waiting: pending, waitingCount: exact),
                const SizedBox(height: 12),
                SurfaceCard(
                  shadow: false,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EndedRow(
                        start: Row(
                          children: [
                            Icon(Icons.trending_up_rounded, size: 16, color: p.primaryText),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(context.l10n.landlordListingPerformance,
                                  style:
                                      TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                            ),
                          ],
                        ),
                        end: TextButton(
                          onPressed: () => context.go(LandlordRoutes.properties),
                          child: Text(context.l10n.landlordManageAll,
                              textAlign: TextAlign.end,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      if (props.error != null && props.items.isNotEmpty)
                        LoadFailedRow(
                            message: context.l10n.landlordPropertiesLoadFailed,
                            onRetry: context.read<LandlordPropertiesCubit>().retry),
                      const SizedBox(height: 12),
                      if (props.loading && props.items.isEmpty)
                        LoadingState(label: context.l10n.commonLoadingDots)
                      else if (failed)
                        ErrorState(
                          boxed: false,
                          title: context.l10n.landlordPropertiesLoadFailed,
                          retryLabel: context.l10n.commonRetry,
                          onRetry: context.read<LandlordPropertiesCubit>().retry,
                        )
                      else if (props.items.isEmpty)
                        Column(
                          children: [
                            Text(
                              context.l10n.landlordNoListingsHint,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 14, color: p.textSecondary),
                            ),
                            // Sample data is for development and the emulators only.
                            if (kDebugMode || const bool.fromEnvironment('USE_EMULATORS')) ...[
                              const SizedBox(height: 12),
                              SmallButton(
                                label: _seeding ? context.l10n.commonLoadingDots : context.l10n.landlordLoadSampleListings,
                                icon: Icons.auto_awesome,
                                onPressed: _seeding ? null : _seed,
                                background: p.primarySoft,
                                foreground: p.primaryText,
                              ),
                            ],
                          ],
                        ),
                      for (final x in top) _PerformanceRow(listing: x, maxViews: maxViews),
                      if (top.isNotEmpty)
                        Center(
                          child: TextButton(
                            onPressed: () => context.push(LandlordRoutes.analytics),
                            child: Text(context.l10n.analyticsViewAll,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText)),
                          ),
                        ),
                    ],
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
                                      fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
                            ),
                            // Large numbers wrap rather than push the title off a narrow screen.
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.7),
                              child: Text(
                                  context.l10n
                                      .landlordViewsFavorites('${listing.views}', '${listing.favoritesCount}'),
                                  textAlign: TextAlign.end,
                                  style: TextStyle(fontSize: 14, color: p.textSecondary)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (listing.views / maxViews).clamp(0, 1).toDouble(),
                          minHeight: 8,
                          backgroundColor: p.chip,
                          color: AppColors.primary,
                        ),
                      ),
                      HiddenListingMark(listing: listing, padding: const EdgeInsets.only(top: 6)),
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
    final style = TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.textPrimary);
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
                decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(stat.icon, size: 16, color: p.primaryText),
              ),
              const SizedBox(height: 8),
              // A number, left to right in either language: the plus of "N+" stays after it.
              if (value == null)
                Text(stat.text, textDirection: TextDirection.ltr, style: style)
              else
                CountUpText(value: value, format: formatNumber, style: style),
              Text(stat.label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.textSecondary)),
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
      if (context.mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (context.mounted) showToast(context, context.l10n.landlordUpdateListingFailed, ToastType.error);
    }
  }

  /// Pausing asks first (students lose sight of the listing); resuming does not.
  Future<void> _togglePause(BuildContext context, Property prop) async {
    final l = context.l10n;
    final pausing = !prop.paused;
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
      if (context.mounted) showToast(context, context.l10n.landlordListingDeleted, ToastType.info);
    } catch (_) {
      if (context.mounted) showToast(context, context.l10n.landlordDeleteListingFailed, ToastType.error);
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
        title: failed ? l.landlordMyProperties : l.landlordMyPropertiesTitle('${live.items.length}'),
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
                          onRetry: context.read<LandlordPropertiesCubit>().retry),
                    if (live.items.isEmpty)
                      EmptyState(
                        icon: Icons.apartment_rounded,
                        title: l.landlordNoPropertiesTitle,
                        subtitle: l.landlordNoPropertiesSubtitle,
                        actionLabel: l.landlordAddProperty,
                        onAction: () => context.push(LandlordRoutes.newProperty),
                      ),
                    for (final prop in live.items) ...[
                      _card(context, prop,
                          requests: liveCount(requestIds[prop.id]?.length ?? 0, requests)),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
    );
  }

  /// A listing with its views and requests. Delete sits in the menu, away from the everyday buttons.
  Widget _card(BuildContext context, Property prop, {required String requests}) {
    final p = context.palette;
    final l = context.l10n;
    Widget figure(IconData icon, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: p.textSecondary),
            const SizedBox(width: 4),
            Flexible(child: Text(text, style: TextStyle(fontSize: 14, color: p.textBody))),
          ],
        );
    return SurfaceCard(
      key: ValueKey('listing-${prop.id}'),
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
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    Text(universityLabel(l, prop.university),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.textSecondary)),
                    const SizedBox(height: 4),
                    Text(l.priceMonthShort(formatEgp(prop.monthlyRent)),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.primaryText)),
                    const SizedBox(height: 4),
                    AvailabilityBadge(status: prop.availability, label: prop.availability.localized(l)),
                    if (prop.inspection case final mark?)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InspectedBadge(label: inspectedText(l, mark)),
                      ),
                    if (prop.paused)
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
                    HiddenListingMark(listing: prop, padding: const EdgeInsets.only(top: 4)),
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
                        Icon(prop.paused ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded,
                            size: 20, color: p.textBody),
                        const SizedBox(width: 10),
                        Flexible(child: Text(prop.paused ? l.landlordResume : l.landlordPause)),
                      ],
                    ),
                  ),
                  PopupMenuItem<void>(
                    onTap: () => _delete(context, prop),
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 20, color: p.dangerText),
                        const SizedBox(width: 10),
                        Flexible(child: Text(l.commonDelete, style: TextStyle(color: p.dangerText))),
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
              figure(Icons.visibility_outlined, l.landlordCardViews(formatNumber(prop.views))),
              figure(Icons.assignment_outlined, l.landlordCardRequests(requests)),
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
                onPressed: () => context.push(LandlordRoutes.editProperty(prop.id)),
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

class BookingRequestsScreen extends StatefulWidget {
  const BookingRequestsScreen({super.key, this.target});

  /// The card to show, asked for when the page opens or while it is open. Booking requests at
  /// first when none is asked for.
  final RequestsTarget? target;

  @override
  State<BookingRequestsScreen> createState() => _BookingRequestsScreenState();
}

enum _ReqTab { needsAnswer, upcoming, history }

class _BookingRequestsScreenState extends State<BookingRequestsScreen> {
  BookingKind _kind = BookingKind.booking;
  _ReqTab _tab = _ReqTab.needsAnswer;

  /// The request a target asked for, followed live: it may be on no loaded page.
  Booking? _focus;
  StreamSubscription<Booking?>? _focusSub;

  @override
  void initState() {
    super.initState();
    final target = widget.target;
    if (target != null) _show(target);
  }

  @override
  void didUpdateWidget(covariant BookingRequestsScreen old) {
    super.didUpdateWidget(old);
    // The tab stays mounted: only a new request moves it, not a rebuild with the old one.
    final target = widget.target;
    if (target != null && !identical(target, old.target)) _show(target);
  }

  @override
  void dispose() {
    _focusSub?.cancel();
    super.dispose();
  }

  void _show(RequestsTarget target) {
    _kind = target.kind;
    _focusSub?.cancel();
    _focusSub = null;
    final focus = _focus = target.focus;
    if (focus == null) return;
    final today = isoDate(DateTime.now());
    _tab = focus.status == BookingStatus.pending && !focus.isExpired(today)
        ? _ReqTab.needsAnswer
        : (focus.isUpcoming(today) ? _ReqTab.upcoming : _ReqTab.history);
    _focusSub = context.services.bookings.watchById(focus.id).listen(
      (b) {
        if (mounted) setState(() => _focus = b);
      },
      // The copy it opened with stays.
      onError: (Object _) {},
    );
  }

  Future<void> _update(Booking b, BookingStatus status, {RejectAnswer? why}) async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    try {
      await context.services.actions.updateBookingStatus(
        me: me,
        booking: b,
        status: status,
        rejectReason: why?.reason,
        rejectNote: why?.note,
      );
      if (mounted) showToast(context, context.l10n.bookingUpdatedTo(status.localized(context.l10n)));
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.landlordRequestUpdateFailed, ToastType.error);
    }
  }

  /// Asks first: the student is told the request was cancelled. Either party may cancel (rules).
  Future<void> _cancel(Booking b) async {
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.landlordCancelRequestTitle,
      message: l.landlordCancelRequestBody,
      confirmLabel: l.landlordCancelRequestAction,
      danger: true,
    );
    if (ok && mounted) await _update(b, BookingStatus.cancelled);
  }

  /// Asks first, and for an optional reason the student will see: a rejected request cannot be reopened.
  Future<void> _reject(Booking b) async {
    final answer = await showRejectDialog(context);
    if (answer != null && mounted) await _update(b, BookingStatus.rejected, why: answer);
  }

  void _chat(Booking b) {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    context.push(
      SharedRoutes.chat,
      extra: ChatArgs(
        threadId: ChatMessage.threadIdFor(b.propertyId, me.id, b.studentId),
        propertyId: b.propertyId,
        propertyTitle: b.propertyTitle,
        peerId: b.studentId,
        // Empty for a deleted student: the chat then offers no reply.
        peerName: b.studentName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // The requests waiting for an answer have their own pages; the others are among the newest requests.
    final all = context.watch<LandlordBookingsCubit>().state;
    final waiting = context.watch<LandlordPendingCubit>().state;
    final blockedPeople = context.watch<BlockedCubit>();
    final blocked = blockedPeople.ids;
    final today = isoDate(DateTime.now());
    bool needsAnswer(Booking b) => b.status == BookingStatus.pending && !b.isExpired(today);

    final byId = {for (final b in all.items) b.id: b};
    for (final b in waiting.items) {
      byId.putIfAbsent(b.id, () => b);
    }
    final focus = _focus;
    if (focus != null) byId.putIfAbsent(focus.id, () => focus);
    // A blocked student's requests are closed, except accepted ones the landlord can still cancel.
    final loaded = byId.values
        .where((b) => !blocked.contains(b.studentId) || b.status == BookingStatus.accepted)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    ({String waiting, String total}) countsOf(BookingKind kind) {
      // Who is blocked decides what counts.
      if (blockedPeople.state.loading) return (waiting: '…', total: '…');
      final ofKind = loaded.where((b) => b.kind == kind);
      return (
        waiting: liveCount(ofKind.where(needsAnswer).length, waiting, also: all),
        total: liveCount(ofKind.length, all),
      );
    }

    final reqs = loaded.where((b) {
      if (b.kind != _kind) return false;
      return switch (_tab) {
        _ReqTab.needsAnswer => needsAnswer(b),
        // What still needs an answer has its own tab.
        _ReqTab.upcoming => b.status == BookingStatus.accepted && b.isUpcoming(today),
        _ReqTab.history => !b.isUpcoming(today),
      };
    }).toList();
    // The request asked for comes first.
    final at = reqs.indexWhere((b) => b.id == focus?.id);
    if (at > 0) reqs.insert(0, reqs.removeAt(at));

    // The list this tab reads further pages of, and whether the tab already has everything it can show.
    final forAnswers = _tab == _ReqTab.needsAnswer;
    final source = forAnswers ? waiting : all;
    final complete = all.isComplete || (forAnswers && waiting.isComplete);
    final failed = !complete && source.error != null;
    void retry() {
      context.read<LandlordBookingsCubit>().retry();
      context.read<LandlordPendingCubit>().retry();
    }

    final labels = {
      _ReqTab.needsAnswer: l.requestsNeedsAnswer,
      _ReqTab.upcoming: l.bookingsUpcoming,
      _ReqTab.history: l.bookingsHistory,
    };

    return Scaffold(
      backgroundColor: p.background,
      appBar: TitleHeader(title: l.landlordRequestsTitle),
      body: RequestsView(
        header: [
          RequestKindCards(selected: _kind, onSelected: (k) => setState(() => _kind = k), countsOf: countsOf),
          const SizedBox(height: 12),
          SegmentedTabs<_ReqTab>(
            value: _tab,
            options: _ReqTab.values,
            labelOf: (t) => labels[t]!,
            onChanged: (t) => setState(() => _tab = t),
            height: 34,
          ),
        ],
        view: (_kind, _tab),
        footer: [
          if (!complete && source.hasMore)
            LoadMoreButton(
              onPressed: forAnswers
                  ? context.read<LandlordPendingCubit>().loadMore
                  : context.read<LandlordBookingsCubit>().loadMore,
            )
          else if (!complete && source.loading && reqs.isNotEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
          const BlockedPeopleRow(),
        ],
        children: [
          if (failed && reqs.isNotEmpty) LoadFailedRow(message: l.requestsLoadFailed, onRetry: retry),
          if (failed && reqs.isEmpty)
            ErrorState(title: l.requestsLoadFailed, retryLabel: l.commonRetry, onRetry: retry),
          if (reqs.isEmpty && !complete && source.loading)
            LoadingState(label: l.commonLoadingDots)
          else if (reqs.isEmpty && !failed)
            EmptyState(
              icon: Icons.assignment_outlined,
              // With pages still unread, nothing here does not mean there is nothing.
              title: complete ? l.landlordNoRequestsInView : l.requestsNoneLoadedYet,
            ),
          for (final b in reqs)
            Padding(
              key: ValueKey(b.id),
              padding: const EdgeInsets.only(bottom: 12),
              child: b.id == focus?.id ? RequestHighlight(child: _card(b, today)) : _card(b, today),
            ),
        ],
      ),
    );
  }

  /// The student's number is for an accepted request: before that, the chat is the way to reach them.
  bool _phoneShown(Booking b) => b.status == BookingStatus.accepted;

  /// The student's name (and phone, when the request carries one). It opens their profile, unless
  /// their account is deleted or the landlord blocked them.
  Widget _studentLine(Booking b) {
    final p = context.palette;
    final l = context.l10n;
    final opens = b.studentId.isNotEmpty &&
        b.studentName.trim().isNotEmpty &&
        !context.read<BlockedCubit>().ids.contains(b.studentId);
    final line = Text.rich(
      TextSpan(
        style: TextStyle(fontSize: 14, color: p.textSecondary),
        children: [
          TextSpan(text: l.landlordStudentPrefix),
          TextSpan(
              text: context.inSentence(personNameText(l, b.studentName)),
              style: TextStyle(fontWeight: FontWeight.w700, color: opens ? p.primaryText : null)),
          if (b.studentPhone.isNotEmpty && _phoneShown(b))
            TextSpan(text: ' (${context.inSentence(b.studentPhone)})'),
        ],
      ),
    );
    if (!opens) return line;
    return Tooltip(
      message: l.studentProfileOpen,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => context.push(LandlordRoutes.student(b.studentId)),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: line),
                // Mirrors itself in right-to-left layouts.
                Icon(Icons.chevron_right_rounded, size: 18, color: p.primaryText),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(Booking b, String today) {
    final p = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((b.isVisit ? context.l10n.landlordVisitRequest : context.l10n.landlordBookingRequest).toUpperCase(),
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: p.primaryText)),
                    UserText(b.propertyTitle,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    const SizedBox(height: 2),
                    _studentLine(b),
                    if (b.studentVerified) ...[
                      const SizedBox(height: 4),
                      Pill(
                        label: context.l10n.profileVerifiedStudent,
                        icon: Icons.verified_rounded,
                        background: p.primarySoft,
                        foreground: p.primaryText,
                      ),
                    ],
                    const SizedBox(height: 2),
                    BookingWhenLine(booking: b),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // A third of the screen at most, so that a long status wraps.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.32),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  BookingStatusBadge(
                      status: b.status,
                      expired: b.isExpired(today),
                      label: b.isExpired(today)
                          ? context.l10n.bookingStatusExpired
                          : b.status.localized(context.l10n)),
                  const SizedBox(height: 6),
                  // Away from the answer buttons, which need the card's width.
                  if (b.studentId.isNotEmpty)
                    CircleIconBtn(
                      icon: Icons.block_rounded,
                      tooltip: context.l10n.blockAction,
                      size: 32,
                      iconSize: 16,
                      foreground: p.textSecondary,
                      onPressed: () => confirmBlock(context,
                          userId: b.studentId, name: b.studentName),
                    ),
                ],
                ),
              ),
            ],
          ),
          if (b.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
              child: UserText('"${b.notes}"', style: TextStyle(fontSize: 14, color: p.textBody)),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (b.status == BookingStatus.pending) ...[
                // A past request can only be rejected: the rules refuse accepting it.
                if (!b.isExpired(today)) ...[
                  Expanded(
                    child: SmallButton(
                      label: context.l10n.commonAccept,
                      expand: true,
                      onPressed: () => _update(b, BookingStatus.accepted),
                      background: AppColors.emerald700,
                      foreground: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SmallButton(
                    label: context.l10n.commonReject,
                    expand: true,
                    onPressed: () => _reject(b),
                    background: p.dangerSoft,
                    foreground: p.dangerText,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.3),
                child: SmallButton(
                  label: context.l10n.commonChat,
                  onPressed: () => _chat(b),
                  background: Colors.transparent,
                  foreground: p.primaryText,
                  border: p.primaryText,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
            ],
          ),
          if (b.status == BookingStatus.pending || b.status == BookingStatus.accepted)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => _cancel(b),
                child: Text(context.l10n.landlordCancelRequestAction,
                    style: TextStyle(color: p.dangerText)),
              ),
            ),
          if (_phoneShown(b) && b.studentPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            PhoneButtons(
              phone: b.studentPhone,
              message: context.l10n.landlordStudentWhatsAppMessage(b.propertyTitle),
            ),
          ],
          RequestActions(booking: b),
        ],
      ),
    );
  }
}
