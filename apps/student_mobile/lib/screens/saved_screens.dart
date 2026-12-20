import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/student_state.dart';
import '../widgets/browsable_listings.dart';
import '../widgets/motion.dart';
import '../widgets/properties_by_ids.dart';
import '../widgets/property_cards.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key, this.pushed = false});

  /// Opened over another page, so it has a way back.
  final bool pushed;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  /// A new attempt loads the listings again.
  int _attempt = 0;

  PreferredSizeWidget _header(BuildContext context, Widget? trailing) {
    final title = context.l10n.savedTitle;
    if (widget.pushed) return SubHeader(title: title, trailing: trailing);
    return TitleHeader(title: title, trailing: trailing);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;
    final compare = context.watch<CompareCubit>().state;
    final favs = me?.favorites ?? const <String>[];

    return PropertiesByIds(
      key: ValueKey(_attempt),
      ids: favs,
      builder: (context, snap) {
        final saved = browsableListings(context, snap.data ?? const <Property>[], keepHidden: true);
        // Only compared items that can still be compared here (saved, existing, not blocked, not
        // hidden) count.
        final comparableIds = {
          for (final x in saved)
            if (!x.hiddenFromStudents) x.id,
        };
        final comparable = compare.where(comparableIds.contains).length;

        return Scaffold(
          backgroundColor: p.background,
          appBar: _header(
            context,
            comparable >= 2
                ? SmallButton(
                    label: context.l10n.savedCompareCount(comparable),
                    icon: Icons.balance_rounded,
                    onPressed: () => context.push(StudentRoutes.compare),
                    background: AppColors.primary,
                    foreground: Colors.white,
                    radius: 999,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  )
                : null,
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (snap.hasError)
                ErrorState(
                  title: context.l10n.savedLoadFailed,
                  retryLabel: context.l10n.commonTryAgain,
                  onRetry: () => setState(() => _attempt++),
                )
              else if (saved.isEmpty && snap.connectionState == ConnectionState.waiting)
                LoadingState(label: context.l10n.commonLoadingDots)
              else if (saved.isEmpty && snap.connectionState == ConnectionState.done)
                EmptyState(
                  icon: Icons.favorite_border_rounded,
                  title: context.l10n.savedEmpty,
                  actionLabel: context.l10n.savedExplore,
                  onAction: () => context.go(StudentRoutes.search),
                ),
              for (final prop in saved) ...[
                PropertyRowCard(
                  property: prop,
                  photoPlace: PhotoPlace.saved,
                  showDistance: false,
                  trailingBottom: prop.hiddenFromStudents
                      ? null
                      : _CompareToggle(
                          selected: compare.contains(prop.id),
                          onTap: () {
                            // A listing that cannot be unselected here (blocked or hidden) must not
                            // take one of the places.
                            final cubit = context.read<CompareCubit>()..keepOnly(comparableIds);
                            final accepted = cubit.toggle(prop.id);
                            if (!accepted) {
                              showToast(context, context.l10n.compareLimit, ToastType.info);
                            }
                          },
                        ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CompareToggle extends StatelessWidget {
  const _CompareToggle({required this.selected, required this.onTap});
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TapArea(
      onTap: onTap,
      selected: selected,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.blue50 : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? AppColors.primary : p.borderStrong),
        ),
        child: Text(
          selected ? context.l10n.compareSelected : context.l10n.compareAdd,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.primaryHover : p.textSecondary,
          ),
        ),
      ),
    );
  }
}

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  /// A new attempt loads the listings again.
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ids = context.watch<CompareCubit>().state;
    final favs = context.watch<SessionCubit>().state.profile?.favorites ?? const <String>[];
    final selected = [
      for (final id in ids)
        if (favs.contains(id)) id,
    ];

    return PropertiesByIds(
      key: ValueKey(_attempt),
      ids: selected,
      builder: (context, snap) {
        final items = browsableListings(context, snap.data ?? const <Property>[]);
        // Every distance from the student's campus, so that they compare.
        final campus = campusOf(context.watch<SessionCubit>().state.profile);
        final rows = <(String, String Function(Property))>[
          (context.l10n.compareRowRent, (x) => formatEgp(x.monthlyRent)),
          (context.l10n.compareRowDeposit, (x) => formatEgp(x.deposit)),
          (context.l10n.compareRowDistance, (x) => listingDistanceText(context.l10n, x, campus: campus)),
          (context.l10n.commonType, (x) => x.type.localized(context.l10n)),
          (context.l10n.commonGender, (x) => x.gender.localized(context.l10n)),
          (context.l10n.compareRowRating, (x) => '${formatRating(x.rating)} ★'),
          (context.l10n.compareRowAmenities, (x) => context.l10n.compareIncluded(x.amenities.length)),
        ];

        return Scaffold(
          backgroundColor: p.surface,
          appBar: SubHeader(title: context.l10n.compareTitle),
          body: snap.hasError
              ? PageState(
                  child: ErrorState(
                    title: context.l10n.compareLoadFailed,
                    retryLabel: context.l10n.commonTryAgain,
                    onRetry: () => setState(() => _attempt++),
                  ),
                )
              : items.isEmpty && snap.connectionState == ConnectionState.waiting
              ? LoadingState(label: context.l10n.commonLoadingDots)
              : items.length < 2
              ? PageState(
                  child: EmptyState(
                    icon: Icons.balance_rounded,
                    title: context.l10n.compareNeedTwo,
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  scrollDirection: Axis.horizontal,
                  child: SingleChildScrollView(
                    child: Table(
                      defaultColumnWidth: const FixedColumnWidth(140),
                      columnWidths: const {0: FixedColumnWidth(96)},
                      border: TableBorder(horizontalInside: BorderSide(color: p.border)),
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      children: [
                        TableRow(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(context.l10n.compareFeature,
                                  style:
                                      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary)),
                            ),
                            for (final x in items)
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    NetImage(url: x.coverPhoto, height: 80, width: double.infinity, radius: 12),
                                    const SizedBox(height: 6),
                                    UserText(x.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                                    if (x.landlordVerified) ...[
                                      const SizedBox(height: 4),
                                      verifiedLandlordBadge(context),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                        for (final (label, fn) in rows)
                          TableRow(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Text(label,
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary)),
                              ),
                              for (final x in items)
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(fn(x),
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textBody)),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// The listings viewed last, which can be removed one by one or all at once. Recommendations learn
/// from this history, so removing from it changes them.
class RecentlyViewedScreen extends StatefulWidget {
  const RecentlyViewedScreen({super.key});

  @override
  State<RecentlyViewedScreen> createState() => _RecentlyViewedScreenState();
}

class _RecentlyViewedScreenState extends State<RecentlyViewedScreen> {
  /// A new attempt loads the listings again.
  int _attempt = 0;

  /// Saves a change to the history of the signed-in student.
  Future<void> _save(Future<void> Function(UniStayActions actions, UserProfile me) change) async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    try {
      await change(context.services.actions, me);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.recentUpdateFailed, ToastType.error);
    }
  }

  Future<void> _clearAll() async {
    final l = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l.recentClearTitle,
      message: l.recentClearMessage,
      confirmLabel: l.recentClearAll,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _save((actions, me) => actions.clearRecentlyViewed(me));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ids = context.watch<SessionCubit>().state.profile?.recentlyViewed ?? const <String>[];

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(
        title: context.l10n.profileRecentlyViewed,
        trailing: ids.isEmpty
            ? null
            : TextButton(
                onPressed: _clearAll,
                style: TextButton.styleFrom(
                    foregroundColor: p.dangerText),
                child: Text(context.l10n.recentClearAll,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
      ),
      body: PropertiesByIds(
        key: ValueKey(_attempt),
        ids: ids,
        builder: (context, snap) {
          // The list follows the history at once, before the listings are loaded again.
          final loaded = {for (final x in snap.data ?? const <Property>[]) x.id: x};
          final viewed = browsableListings(context, [
            for (final id in ids)
              if (loaded[id] != null) loaded[id]!,
          ], keepHidden: true);
          if (snap.hasError) {
            return _centred(ErrorState(
              title: context.l10n.recentLoadFailed,
              retryLabel: context.l10n.commonTryAgain,
              onRetry: () => setState(() => _attempt++),
            ));
          }
          if (viewed.isEmpty) {
            return snap.connectionState == ConnectionState.waiting
                ? LoadingState(label: context.l10n.commonLoadingDots)
                : _centred(EmptyState(icon: Icons.visibility_outlined, title: context.l10n.recentEmpty));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final prop in viewed)
                Padding(
                  key: ValueKey(prop.id),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _card(context, prop),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _centred(Widget child) => ListView(padding: const EdgeInsets.all(16), children: [child]);

  Widget _card(BuildContext context, Property prop) {
    final p = context.palette;
    final photoTag = listingPhotoTag(PhotoPlace.viewed, prop.id);
    return SurfaceCard(
      onTap: () => openProperty(context, prop.id, from: ListingOpening(preview: prop, photoTag: photoTag)),
      child: Row(
        children: [
          ListingHero(tag: photoTag, child: NetImage(url: prop.coverPhoto, width: 80, height: 80, radius: 12)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UserText(prop.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                UserText(prop.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: p.textSecondary)),
                const SizedBox(height: 4),
                Text(context.l10n.priceMonthShort(formatEgp(prop.monthlyRent)),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.primaryText)),
                const SizedBox(height: 4),
                listingStatusBadge(context, prop),
                if (prop.inspection case final mark?)
                  Padding(padding: const EdgeInsets.only(top: 4), child: inspectedBadge(context, mark)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              HeartOverlayButton(propertyId: prop.id),
              const SizedBox(height: 4),
              IconButton(
                tooltip: context.l10n.recentRemove,
                icon: Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
                onPressed: () => _save((actions, me) => actions.removeRecentlyViewed(me, prop.id)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
