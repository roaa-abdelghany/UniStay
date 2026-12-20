import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/learning_cubit.dart';
import '../state/student_state.dart';
import '../widgets/browsable_listings.dart';
import '../widgets/motion.dart';
import '../widgets/property_cards.dart';
import '../widgets/recommendations.dart';
import '../widgets/skeletons.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// A sideways row of fewer listings than this says too little to take up room: it is hidden.
  static const _minStrip = 2;

  late final _search = TextEditingController(text: context.read<SearchCubit>().state.query);

  /// Hearts tapped on the recommendations: whether each listing was saved before the first tap. The
  /// ranking keeps using that until the student refreshes the feed, so a card does not leave from
  /// under the finger (saved listings rank after the others).
  final _held = <String, bool>{};
  String? _heldFor;

  /// The listings viewed before the first one was opened from the deck, which the ranking keeps
  /// using likewise: the deck is as it was left when the student comes back.
  List<String>? _heldViews;

  /// What was learned as the recommendations are ranked with it: read again when the feed is loaded
  /// anew or the student changes their learning settings, not after each action.
  LearnedWeights? _learned;
  Object? _learnedFor;

  void _hold(String id) {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    setState(() => _held.putIfAbsent(id, () => me.favorites.contains(id)));
  }

  void _holdViews(String id) {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    setState(() => _heldViews ??= me.recentlyViewed);
  }

  /// [me] as the recommendations are ranked for.
  UserProfile? _rankedFor(UserProfile? me) {
    if (_heldFor != me?.id) {
      _held.clear();
      _heldViews = null;
      _heldFor = me?.id;
    }
    if (me == null || (_held.isEmpty && _heldViews == null)) return me;
    return me.copyWith(recentlyViewed: _heldViews, favorites: [
      ...me.favorites.where((id) => !_held.containsKey(id)),
      for (final MapEntry(:key, :value) in _held.entries)
        if (value) key,
    ]);
  }

  Future<void> _reload() {
    setState(() {
      _held.clear();
      _heldViews = null;
      _learnedFor = null;
    });
    context.read<NotInterestedCubit>().forgetBroughtBack();
    return context.read<HomeFeedCubit>().load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final feed = context.watch<HomeFeedCubit>().state;
    // The filters set in the app: the recommendations are ranked by how much of them each listing meets.
    final filters = context.watch<SearchCubit>().state.filters;
    final me = context.watch<SessionCubit>().state.profile;
    final bookings = context.watch<StudentBookingsCubit>().state.items;
    // Everything on the page follows the university the feed was loaded for.
    final chosen = feed.university;
    final everywhere = chosen == Catalog.allUniversities;
    List<Property> here(List<Property> listings) => everywhere
        ? listings
        : [
            for (final x in listings)
              if (x.university == chosen) x,
          ];
    final pool = here(browsableListings(context, feed.pool));
    final featured = here(browsableListings(context, feed.featured));
    final nearest = here(browsableListings(context, feed.nearest));
    final byId = {for (final x in pool) x.id: x};
    final notInterested = context.watch<NotInterestedCubit>();
    final learning = context.watch<LearningCubit?>()?.state;
    final learnedFor = (me?.id, learning?.version, identityHashCode(feed.candidates));
    if (_learnedFor != learnedFor) {
      _learnedFor = learnedFor;
      _learned = learning?.ranking;
    }
    var rankedFor = _rankedFor(me);
    // A chosen university is the campus the listings are scored, explained and measured from.
    if (!everywhere) rankedFor = rankedFor?.copyWith(university: chosen);
    // The whole pool is ranked, those left out included, so that the order of the deck stays the
    // same as cards are refused and brought back.
    final ranking = {
      for (final rec in computeRecommendations(
        rankedFor,
        pool,
        limit: pool.length,
        page: RecommendationsSection.page,
        history: feed.history,
        requested: {for (final b in bookings) b.propertyId},
        learned: _learned,
        filters: filters,
        filterCampus: me?.university,
      ))
        rec.propertyId: rec,
    };
    final leftOut = notInterested.state.toSet();
    bool inDeck(String id) => ranking.containsKey(id);
    final picks = <RecommendedListing>[
      // What Undo brought back leads the queue.
      for (final id in {...notInterested.broughtBack.where(inDeck), ...ranking.keys})
        if (!leftOut.contains(id)) (rec: ranking[id]!, property: byId[id]!),
    ];
    final deck = (
      picks: picks,
      refused: notInterested.refusedCount(inDeck),
      passed: ranking.keys.where(leftOut.contains).length,
      undo: notInterested.undoable(inDeck) == null ? null : () => _undo(inDeck),
      redo: notInterested.redoable(inDeck) == null ? null : () => _redo(inDeck),
    );
    // Counts the card in front, to learn from what is passed over. Another tab is not on screen.
    if (_learned != null && picks.isNotEmpty && TickerMode.valuesOf(context).enabled) {
      final cubit = context.read<LearningCubit>();
      final front = picks.first.property;
      WidgetsBinding.instance.addPostFrameCallback((_) => cubit.shown([front]));
    }
    // The listings viewed last, newest first, among those the feed has loaded. The latest copy wins.
    final loaded = {for (final x in [...feed.history, ...feed.pool]) x.id: x};
    final viewed = here(browsableListings(context, [
      for (final id in me?.recentlyViewed ?? const <String>[])
        if (loaded[id] != null) loaded[id]!,
    ])).take(6).toList();

    // Keep the field in sync when the query is changed elsewhere (Search tab).
    return BlocListener<SearchCubit, SearchState>(
      listenWhen: (a, b) => a.query != b.query || !identical(a.sentence, b.sentence),
      listener: (_, s) {
        if (_search.text != s.query) _search.text = s.query;
      },
      child: _buildBody(context, p, feed, featured, nearest, deck, viewed, pool.isEmpty),
    );
  }

  /// Leaves [property] out of the recommendations, its card leaving to [side].
  bool _refuse(Property property, int side) {
    final cubit = context.read<NotInterestedCubit>();
    if (cubit.state.contains(property.id)) return false;
    final lesson = context.read<LearningCubit?>()?.dismiss(property.id, listing: property);
    return cubit.refuse(property.id, side: side, lesson: lesson);
  }

  void _undo(bool Function(String id) inDeck) {
    final lesson = context.read<NotInterestedCubit>().undo(inDeck)?.lesson;
    if (lesson != null) context.read<LearningCubit?>()?.takeBack(lesson);
  }

  void _redo(bool Function(String id) inDeck) {
    final lesson = context.read<NotInterestedCubit>().redo(inDeck)?.lesson;
    if (lesson != null) context.read<LearningCubit?>()?.reapply(lesson);
  }

  void _showEverywhere() =>
      context.read<SearchCubit>().updateFilters((f) => withUniversity(f, Catalog.allUniversities));

  Widget _buildBody(BuildContext context, UniPalette p, HomeFeed feed, List<Property> featured,
      List<Property> nearest, _Deck deck, List<Property> viewed, bool nothingToShow) {
    final chosen = feed.university;
    final everywhere = chosen == Catalog.allUniversities;
    // The campus distances are measured from.
    final campus = everywhere ? campusOf(context.watch<SessionCubit>().state.profile) : chosen;
    final hidden = context.read<NotInterestedCubit>().state.length;
    final fetching = feed.loading && feed.isEmpty;
    final header = <Widget>[
      if (feed.isEmpty && feed.failed) ...[
        ErrorState(
          title: context.l10n.homeLoadFailed,
          retryLabel: context.l10n.commonTryAgain,
          onRetry: _reload,
        ),
        if (!everywhere)
          Center(
            child: TextButton(
              onPressed: _showEverywhere,
              style: TextButton.styleFrom(foregroundColor: p.primaryText),
              child: Text(context.l10n.homeShowAllUniversities,
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
      ] else if (!everywhere && !feed.loading && !feed.failed && nothingToShow)
        EmptyState(
          icon: Icons.school_outlined,
          title: context.l10n.homeNoneForUniversity(shortUniversityLabel(context.l10n, chosen)),
          subtitle: context.l10n.homeNoneForUniversitySubtitle,
          actionLabel: context.l10n.homeShowAllUniversities,
          onAction: _showEverywhere,
        )
      else if (feed.isEmpty && !feed.loading)
        EmptyState(
          icon: Icons.home_work_outlined,
          title: context.l10n.homeNoListings,
          subtitle: context.l10n.homeNoListingsSubtitle,
        )
      else ...[
        if (deck.picks.isNotEmpty || deck.passed > 0) ...[
          RecommendationsSection(
            picks: deck.picks,
            onSaveTap: _hold,
            onOpen: _holdViews,
            campus: campus,
            onRefuse: _refuse,
            onUndo: deck.undo,
            onRedo: deck.redo,
            move: context.read<NotInterestedCubit>().lastMove,
            refused: deck.refused,
            passed: deck.passed,
            hidden: hidden,
            onShowHidden: () => context.read<NotInterestedCubit>().reset(),
          ),
          const SizedBox(height: 24),
        ],
        // With a university chosen, even one listing of it says something.
        if (viewed.length >= (everywhere ? _minStrip : 1)) ...[
          _ContinueLooking(listings: viewed),
          const SizedBox(height: 20),
        ],
        if (featured.length >= _minStrip) ...[
          SectionHeader(
            title: context.l10n.homeFeatured,
            action: context.l10n.commonSeeAll,
            onAction: () => context.go(StudentRoutes.search),
          ),
          _FeaturedStrip(listings: featured),
          const SizedBox(height: 20),
        ],
        SectionHeader(
          title: context.l10n.homeNearest,
          action: context.l10n.commonSeeAll,
          onAction: () {
            // With every university, distance is measured from each listing's campus, so show the
            // student's own (a university that is no longer listed is left out: the selector cannot
            // show it), and count the listings of every university from that campus. A chosen
            // university stays chosen: its listings are measured from it.
            context.read<SearchCubit>().updateFilters((f) => everywhere
                ? f.copyWith(
                    university: campus == null ? null : Catalog.allUniversities,
                    distanceFrom: campus,
                    sortBy: SortBy.distance)
                : withUniversity(f, chosen).copyWith(sortBy: SortBy.distance));
            context.go(StudentRoutes.search);
          },
        ),
        // Not read is not the same as nothing there.
        if (nearest.isEmpty && !feed.loading && feed.failed)
          ErrorState(
            title: context.l10n.homeLoadFailed,
            retryLabel: context.l10n.commonTryAgain,
            onRetry: _reload,
          )
        else if (nearest.isEmpty && !feed.loading)
          EmptyState(
            icon: Icons.search_rounded,
            title: context.l10n.searchNoResults,
            actionLabel: context.l10n.commonResetFilters,
            onAction: () {
              _search.clear();
              context.read<SearchCubit>().resetAll();
            },
          ),
      ],
    ];

    return Scaffold(
      backgroundColor: p.background,
      floatingActionButton: FloatingActionButton(
        // Its own tag: other tabs stay mounted and may have buttons of their own.
        heroTag: 'assistant',
        tooltip: context.l10n.assistantOpen,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push(StudentRoutes.assistant),
        child: const Icon(Icons.support_agent_rounded),
      ),
      // The status bar keeps the header's colour while the page scrolls under it.
      body: ColoredBox(
        color: p.surface,
        child: SafeArea(
          bottom: false,
          child: ColoredBox(
            color: p.background,
            child: RefreshIndicator(
              onRefresh: _reload,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // The header collapses on scroll: the logo and the filters leave, and the
                  // search box stays.
                  const SliverToBoxAdapter(child: _HomeTitle()),
                  PinnedHeaderSliver(child: _HomeSearch(controller: _search)),
                  const SliverToBoxAdapter(child: _HomeFilters()),
                  if (fetching)
                    const SliverToBoxAdapter(child: HomeSkeleton(shrinkWrap: true))
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      sliver: SliverList(delegate: SliverChildListDelegate(header)),
                    ),
                    // Nearest listings are built on demand as the user scrolls.
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverList.builder(
                        itemCount: nearest.length,
                        itemBuilder: (_, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: PropertyRowCard(
                              property: nearest[i], photoPlace: PhotoPlace.nearest, distanceFrom: campus),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the deck of recommendations shows and can do.
typedef _Deck = ({
  List<RecommendedListing> picks,
  int refused,
  int passed,
  VoidCallback? undo,
  VoidCallback? redo,
});

/// The featured listings side by side. All are as tall as the tallest, which follows its content,
/// so large text fits.
class _FeaturedStrip extends StatelessWidget {
  const _FeaturedStrip({required this.listings});
  final List<Property> listings;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, listing) in listings.indexed)
                Padding(
                  key: ValueKey(listing.id),
                  padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 14),
                  child: FeaturedPropertyCard(property: listing, photoPlace: PhotoPlace.featured),
                ),
            ],
          ),
        ),
      );
}

/// A sideways row of the listings viewed last. Its height follows the cards, so large text fits.
class _ContinueLooking extends StatelessWidget {
  const _ContinueLooking({required this.listings});
  final List<Property> listings;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: context.l10n.homeContinueLooking,
            action: context.l10n.commonSeeAll,
            onAction: () => context.push(StudentRoutes.recentlyViewed),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, listing) in listings.indexed)
                  Padding(
                    key: ValueKey(listing.id),
                    padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 12),
                    child: CompactPropertyCard(property: listing, photoPlace: PhotoPlace.recent),
                  ),
              ],
            ),
          ),
        ],
      );
}

/// The first part of the header: the logo, the map and the notifications.
class _HomeTitle extends StatelessWidget {
  const _HomeTitle();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unread = context.watch<NotificationsCubit>().unread;
    return ColoredBox(
      color: p.surface,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 9, 0),
        child: Row(
          children: [
            // Shrinks, instead of pushing the buttons off a narrow screen, where text is very large.
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: UniStayLogo(size: LogoSize.sm),
              ),
            ),
            const SizedBox(width: 8),
            CircleIconBtn(
              icon: Icons.map_outlined,
              size: 34,
              iconSize: 16,
              tooltip: context.l10n.commonMapView,
              background: p.primarySoft,
              foreground: p.primaryText,
              onPressed: () => context.go(StudentRoutes.map),
            ),
            CircleIconBtn(
              icon: Icons.notifications_none_rounded,
              size: 34,
              iconSize: 16,
              tooltip: context.l10n.notificationsTitle,
              background: p.chip,
              foreground: p.textBody,
              badge: unread,
              onPressed: () => context.push(SharedRoutes.notifications),
            ),
          ],
        ),
      ),
    );
  }
}

/// The search box, which stays at the top while the page scrolls.
class _HomeSearch extends StatelessWidget {
  const _HomeSearch({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: SearchBox(
        controller: controller,
        hint: context.l10n.searchPlaceholder,
        clearTooltip: context.l10n.commonClearSearch,
        onChanged: (v) => context.read<SearchCubit>().setQuery(v),
        onSubmitted: (v) {
          if (v.trim().isEmpty) return;
          final me = context.read<SessionCubit>().state.profile;
          if (me != null) context.services.actions.saveRecentSearch(me, v).catchError((_) {});
          context.read<SearchCubit>().submit(v);
          context.go(StudentRoutes.search);
        },
      ),
    );
  }
}

/// The university and the way to the filters, under the search box.
class _HomeFilters extends StatelessWidget {
  const _HomeFilters();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filters = context.watch<SearchCubit>().state.filters;
    return ColoredBox(
      color: p.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: EndedRow(
          maxEnd: 0.42,
          gap: 8,
          start: UniversityPill(
            value: filters.university,
            onChanged: (u) => context.read<SearchCubit>().updateFilters((f) => withUniversity(f, u)),
          ),
          end: SmallButton(
            label: context.l10n.filtersTitle,
            icon: Icons.tune_rounded,
            onPressed: () => context.push(StudentRoutes.filters),
            background: p.surface,
            foreground: p.textBody,
            border: p.borderStrong,
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        ),
      ),
    );
  }
}

/// Blue-tinted university selector pill.
class UniversityPill extends StatelessWidget {
  const UniversityPill({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = p.primaryText;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
      decoration: BoxDecoration(
        color: context.isDark ? AppColors.slate800 : AppColors.blue50.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
      ),
      // Drawn over the pill, so the border takes nothing from the room to touch.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: context.isDark ? AppColors.slate700 : AppColors.blue200),
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined, size: 14, color: c),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () async {
                final u = await pickUniversity(context, selected: value, includeAll: true);
                if (u != null) onChanged(u);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          universityLabel(context.l10n, value),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c),
                        ),
                      ),
                    ),
                    Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: c),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
