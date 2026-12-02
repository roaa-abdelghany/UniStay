import 'dart:math';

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
import '../widgets/property_cards.dart';
import '../widgets/search_chips.dart';
import '../widgets/skeletons.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _ctrl = TextEditingController(text: context.read<SearchCubit>().state.query);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final me = context.read<SessionCubit>().state.profile;
    if (me != null && v.trim().isNotEmpty) {
      context.services.actions.saveRecentSearch(me, v).catchError((_) {});
    }
    context.read<SearchCubit>().submit(v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final search = context.watch<SearchCubit>().state;
    final me = context.watch<SessionCubit>().state.profile;
    final results = context.watch<SearchResultsCubit>().state;

    return BlocListener<SearchCubit, SearchState>(
      // Also after a submitted search, which may leave the same query behind new text.
      listenWhen: (a, b) => a.query != b.query || !identical(a.sentence, b.sentence),
      listener: (_, s) {
        if (_ctrl.text != s.query) _ctrl.text = s.query;
      },
      child: Scaffold(
        backgroundColor: p.background,
        body: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: p.surface,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1))
                ],
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SearchBox(
                              controller: _ctrl,
                              hint: context.l10n.searchPlaceholder,
                              clearTooltip: context.l10n.commonClearSearch,
                              showClear: search.query.isNotEmpty,
                              onClear: () {
                                _ctrl.clear();
                                context.read<SearchCubit>().setQuery('');
                              },
                              onChanged: (v) => context.read<SearchCubit>().setQuery(v),
                              onSubmitted: _submit,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: context.l10n.filtersTitle,
                            onPressed: () => context.push(StudentRoutes.filters),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.square(48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // The map button moves under the order where the two do not fit side by side.
                      LayoutBuilder(
                        builder: (context, box) => SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              _SortPicker(
                                value: search.filters.sortBy,
                                width: min(box.maxWidth, MediaQuery.textScalerOf(context).scale(180)),
                              ),
                              SmallButton(
                                label: context.l10n.commonMapView,
                                icon: Icons.map_outlined,
                                onPressed: () => context.go(StudentRoutes.map),
                                background: p.primarySoft,
                                foreground: p.primaryText,
                                radius: 8,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SearchFilterChips(padding: EdgeInsets.only(top: 6)),
                      if (me != null && me.recentSearches.isNotEmpty)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Text(context.l10n.searchRecent,
                                  style: TextStyle(fontSize: 12, color: p.textMuted)),
                              for (final term in me.recentSearches)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(start: 6),
                                  child: TapArea(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () {
                                      final cubit = context.read<SearchCubit>()..submit(term);
                                      _ctrl.text = cubit.state.query;
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: p.chip,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: UserText(term, style: TextStyle(fontSize: 12, color: p.textBody)),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: results.loading && results.items.isEmpty
                  ? const SearchSkeleton()
                  : _ResultsList(
                      results: results,
                      onReset: () {
                        _ctrl.clear();
                        context.read<SearchCubit>().resetAll();
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The order of the results. The chosen one takes a second line where one is not enough.
class _SortPicker extends StatelessWidget {
  const _SortPicker({required this.value, required this.width});

  final SortBy value;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textBody);
    return Container(
      width: width,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8)),
      // Drawn over the box, so the border takes nothing from the room to touch.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.borderStrong),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<SortBy>(
          value: value,
          isExpanded: true,
          itemHeight: null,
          dropdownColor: p.surface,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: p.textBody),
          style: style,
          items: [
            for (final s in SortBy.values) DropdownMenuItem(value: s, child: Text(s.localized(context.l10n))),
          ],
          // The others take no room, so the button is as tall as the chosen one needs.
          selectedItemBuilder: (context) => [
            for (final s in SortBy.values)
              if (s != value)
                const SizedBox.shrink()
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    heightFactor: 1,
                    child: Text(s.localized(context.l10n), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ),
          ],
          onChanged: (s) {
            if (s != null) context.read<SearchCubit>().updateFilters((f) => f.copyWith(sortBy: s));
          },
        ),
      ),
    );
  }
}

/// The paged result list. Next pages load when the user nears the end, and always from a
/// "Load more" button as well, so an empty page that reports more results never loops.
class _ResultsList extends StatelessWidget {
  const _ResultsList({required this.results, required this.onReset});
  final SearchResults results;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = browsableListings(context, results.items);
    final cubit = context.read<SearchResultsCubit>();
    // The campus the distances are shown from: the one chosen, or the student's own for a
    // nearest-first order over every university.
    final filters = context.watch<SearchCubit>().state.filters;
    final campus = filters.measuredFrom(campusOf(context.watch<SessionCubit>().state.profile)).distanceFrom;

    final children = <Widget>[
      // A search that failed has no count: "0 found" would say there is nothing.
      if (!(results.failed && items.isEmpty))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
              results.hasMore
                  ? context.l10n.searchFoundPlus(items.length)
                  : context.l10n.searchFound(items.length),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary)),
        ),
      // A campus the student chose is named by a chip already.
      if (campus != null && filters.distanceFrom == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(context.l10n.searchDistancesFrom(shortUniversityLabel(context.l10n, campus)),
              style: TextStyle(fontSize: 14, color: p.textSecondary)),
        ),
      if (items.isEmpty && !results.loading && !results.failed && !results.hasMore)
        EmptyState(
          icon: Icons.search_rounded,
          title: context.l10n.searchNoResults,
          actionLabel: context.l10n.commonResetFilters,
          onAction: onReset,
        ),
      for (final prop in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: PropertyLargeCard(property: prop, photoPlace: PhotoPlace.search, distanceFrom: campus),
        ),
      if (results.failed)
        ErrorState(
          title: context.l10n.searchLoadFailed,
          retryLabel: context.l10n.commonTryAgain,
          onRetry: () => results.items.isEmpty ? cubit.refresh() : cubit.loadMore(),
        )
      else if (results.loadingMore)
        const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
      else if (results.hasMore)
        Center(
          child: SmallButton(
            label: context.l10n.commonLoadMore,
            icon: Icons.expand_more_rounded,
            onPressed: () => cubit.loadMore(),
            background: p.primarySoft,
            foreground: p.primaryText,
            radius: 8,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        ),
    ];

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 400) cubit.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: cubit.refresh,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: children.length,
          itemBuilder: (_, i) => children[i],
        ),
      ),
    );
  }
}
