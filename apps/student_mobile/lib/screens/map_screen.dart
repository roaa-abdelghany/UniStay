import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/student_state.dart';
import '../widgets/browsable_listings.dart';
import '../widgets/property_cards.dart';
import '../widgets/search_chips.dart';
import '../widgets/university_route.dart';

/// Campus map with a price pin for every listing that has a position. Choosing a listing draws the
/// direct line to it from the university, with the distance and walking time.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.focusId, this.focusRequest});
  final String? focusId;

  /// Differs each time the map is asked to show [focusId] again.
  final String? focusRequest;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// The listing chosen, with a pin, from the map or by the page that opened the map.
  String? _focusedId;

  /// The preview card was closed, so none is suggested until a pin is chosen.
  bool _closed = false;

  /// The chosen listing as read by its id: it stays chosen when the search no longer lists it, as
  /// after another university is picked.
  Property? _read;
  StreamSubscription<Property?>? _reading;

  /// The room taken by what floats over the map, so that the line is framed clear of it.
  double _topHeight = 0;
  double _cardHeight = 0;

  late final _search = TextEditingController(text: context.read<SearchCubit>().state.query);
  final _camera = UniMapController();

  @override
  void initState() {
    super.initState();
    final id = widget.focusId;
    if (id != null) _focus(id);
  }

  @override
  void didUpdateWidget(covariant MapScreen old) {
    super.didUpdateWidget(old);
    final id = widget.focusId;
    if (id != null && (id != old.focusId || widget.focusRequest != old.focusRequest)) _focus(id);
  }

  @override
  void dispose() {
    _reading?.cancel();
    _search.dispose();
    _camera.dispose();
    super.dispose();
  }

  /// The campus distances are measured from, else the chosen university's, else the student's,
  /// else the default one.
  static ({double lat, double lng}) _campusCenter(SearchState search, UserProfile? me) {
    final university = search.filters.measureCampus ?? me?.university ?? Catalog.defaultUniversity;
    return Catalog.locationOf(university) ??
        Catalog.locationOf(Catalog.defaultUniversity) ??
        (lat: 30.0444, lng: 31.2357);
  }

  void _focus(String id) {
    _focusedId = id;
    _closed = false;
    _reading?.cancel();
    if (_read?.id != id) _read = null;
    _reading = context.services.properties.watchById(id).listen(
      (property) {
        if (mounted) setState(() => _read = property);
      },
      // What the search lists is still shown.
      onError: (Object _) {},
    );
  }

  void _select(Property prop) {
    setState(() {
      _read = prop;
      _focus(prop.id);
    });
  }

  void _close() {
    _reading?.cancel();
    _reading = null;
    setState(() {
      _focusedId = null;
      _read = null;
      _closed = true;
    });
  }

  void _tapMap() {
    // A first tap away from the search field only puts the keyboard away.
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      focus!.unfocus();
      return;
    }
    _close();
  }

  /// A card on its way out is neither read out nor tapped. Both are wrapped alike, so that a card
  /// keeps its state as it leaves.
  static Widget _cardSlot(Widget card, {required bool leaving}) => KeyedSubtree(
        key: card.key,
        child: ExcludeSemantics(excluding: leaving, child: IgnorePointer(ignoring: leaving, child: card)),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final search = context.watch<SearchCubit>().state;
    final me = context.watch<SessionCubit>().state.profile;
    final results = context.watch<SearchResultsCubit>().state;
    final shown = browsableListings(context, results.items);
    final mapped = browsableListings(context, results.mapped);
    final unmapped = shown.length - mapped.length;

    final read = _read;
    final byId = browsableListings(context, [if (read != null && read.id == _focusedId) read]);
    Property? selected;
    for (final x in [...mapped, ...shown, ...byId]) {
      if (x.id == _focusedId) {
        selected = x;
        break;
      }
    }
    final focused = selected ?? (_closed || mapped.isEmpty ? null : mapped.first);
    final route = focused == null ? null : UniversityRoute.of(focused, filters: search.filters, me: me);
    // With a line the camera frames it; without one to draw it stays on the campus, or on a chosen pin.
    final pin = selected != null && !route!.drawable ? route.to : null;
    final center = pin ?? _campusCenter(search, me);
    // The chosen pin lies above the others.
    final pins = [
      for (final x in mapped)
        if (x.id != selected?.id) x,
      if (selected != null) selected,
    ];
    final top = MediaQuery.of(context).padding.top + 16;

    // A line is drawn, and its way along streets looked for, for a chosen listing only.
    return StreetRouteBuilder(
      route: selected == null ? null : route,
      builder: (context, found) {
        final routed = found ?? route;
        final line = selected == null ? null : routed!.line(context.l10n);
        return Scaffold(
      body: BlocListener<SearchCubit, SearchState>(
        listenWhen: (a, b) => a.query != b.query || !identical(a.sentence, b.sentence),
        listener: (_, s) {
          if (_search.text != s.query) _search.text = s.query;
        },
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: UniMap(
                  center: center,
                  zoom: pin == null ? 14 : 16,
                  controller: _camera,
                  route: line,
                  routePadding: EdgeInsets.only(top: top + _topHeight, bottom: _cardHeight + 14),
                  onTap: (_, __) => _tapMap(),
                  // keeps the map credit above the listing preview card
                  attributionInset: focused == null ? 0 : _cardHeight + 18,
                  markers: [
                    for (final prop in pins)
                      if (prop.lat != null && prop.lng != null)
                        UniMapMarker(
                          key: ValueKey(prop.id),
                          lat: prop.lat!,
                          lng: prop.lng!,
                          width: PriceTagPin.markerSize(context).width,
                          height: PriceTagPin.markerSize(context).height,
                          above: true,
                          child: Semantics(
                            container: true,
                            button: true,
                            selected: focused?.id == prop.id,
                            // Which listing the price is of.
                            label: prop.title,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _select(prop),
                              // The whole marker is touched; the pin stands at its foot, on the place.
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: AnimatedScale(
                                  scale: focused?.id == prop.id ? 1.12 : 1,
                                  alignment: Alignment.bottomCenter,
                                  curve: Curves.easeOutBack,
                                  duration: motionDuration(context, const Duration(milliseconds: 220)),
                                  child: PriceTagPin(
                                    label: formatEgpShort(prop.monthlyRent),
                                    active: focused?.id == prop.id,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
              // Top floating search bar and controls.
              Positioned(
                top: top,
                left: 16,
                right: 16,
                child: _HeightReporter(
                  onHeight: (height) {
                    if (mounted && height != _topHeight) setState(() => _topHeight = height);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.border),
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2)),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, size: 16, color: p.textMuted),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _search,
                                      onChanged: (v) => context.read<SearchCubit>().setQuery(v),
                                      onSubmitted: (v) => context.read<SearchCubit>().submit(v),
                                      textInputAction: TextInputAction.search,
                                      style: TextStyle(
                                          fontSize: 14, fontWeight: FontWeight.w500, color: p.textPrimary),
                                      decoration: InputDecoration(
                                        hintText: context.l10n.mapSearchHint,
                                        hintStyle: TextStyle(fontSize: 14, color: p.textMuted),
                                        filled: false,
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          CircleIconBtn(
                            icon: Icons.tune_rounded,
                            iconSize: 16,
                            background: p.surface,
                            foreground: p.textBody,
                            shadow: true,
                            tooltip: context.l10n.filtersTitle,
                            onPressed: () => context.push(StudentRoutes.filters),
                          ),
                          CircleIconBtn(
                            icon: Icons.view_list_rounded,
                            iconSize: 16,
                            tooltip: context.l10n.mapListView,
                            background: AppColors.primary,
                            foreground: Colors.white,
                            shadow: true,
                            onPressed: () => context.go(StudentRoutes.search),
                          ),
                        ],
                      ),
                      const SearchFilterChips(padding: EdgeInsets.only(top: 6), floating: true),
                      const SizedBox(height: 10),
                      // A map that could not be read says so, instead of looking empty.
                      if (results.failed) ...[
                        Material(
                          color: p.surface,
                          elevation: 2,
                          borderRadius: BorderRadius.circular(16),
                          child: LoadFailedRow(
                            message: context.l10n.searchLoadFailed,
                            onRetry: () {
                              final cubit = context.read<SearchResultsCubit>();
                              unawaited(results.items.isEmpty ? cubit.refresh() : cubit.loadMore());
                            },
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Row(
                        children: [
                          _FloatingPill(
                            icon: Icons.navigation_outlined,
                            label: context.l10n.mapClosest,
                            active: false,
                            iconColor: AppColors.primary,
                            onTap: () {
                              if (shown.isEmpty) {
                                showToast(context, context.l10n.mapNoMatches, ToastType.info);
                                return;
                              }
                              if (mapped.isEmpty) {
                                showToast(context, context.l10n.mapNoLocation, ToastType.info);
                                return;
                              }
                              // All measured from one campus.
                              final campus =
                                  search.filters.measureCampus ?? campusOf(me) ?? Catalog.defaultUniversity;
                              double km(Property x) => x.distanceTo(campus) ?? double.infinity;
                              final nearest = [...mapped]..sort((a, b) => km(a).compareTo(km(b)));
                              _select(nearest.first);
                              showToast(context, context.l10n.mapCentered(nearest.first.title), ToastType.info);
                            },
                          ),
                        ],
                      ),
                      if (unmapped > 0 || results.hasMore) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (unmapped > 0)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: p.surface.withValues(alpha: 0.95),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    context.l10n.mapUnmapped(unmapped),
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary),
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (results.hasMore)
                              SmallButton(
                                label: results.loadingMore
                                    ? context.l10n.commonLoadingDots
                                    : context.l10n.commonLoadMore,
                                onPressed:
                                    results.loadingMore ? null : () => context.read<SearchResultsCubit>().loadMore(),
                                background: p.surface,
                                foreground: p.primaryText,
                                radius: 999,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                // A new card rises into the place of the one before.
                child: AnimatedSwitcher(
                  duration: motionDuration(context, const Duration(milliseconds: 280)),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position:
                          animation.drive(Tween(begin: const Offset(0, 0.12), end: Offset.zero)),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      for (final old in previous) _cardSlot(old, leaving: true),
                      if (current != null) _cardSlot(current, leaving: false),
                    ],
                  ),
                  child: focused == null
                      ? const SizedBox(key: ValueKey('map-no-card'), width: double.infinity)
                      : _HeightReporter(
                          key: ValueKey((focused.id, selected != null)),
                          onHeight: (height) {
                            if (mounted && height != _cardHeight) setState(() => _cardHeight = height);
                          },
                          child: _PreviewCard(
                            property: focused,
                            route: selected == null ? route! : routed!,
                            selected: selected != null,
                            // Leaves most of a short screen to the map; the rest scrolls.
                            maxHeight: math.min(
                              math.max(220, box.maxHeight * (_largeText(context) ? 0.45 : 0.55)),
                              box.maxHeight - 28,
                            ),
                            onSelect: () => _select(focused),
                            onClose: _close,
                          ),
                        ),
                ),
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

bool _largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) > 19;

/// Tells how tall its child is whenever that changes.
class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({super.key, required this.onHeight, required Widget super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderHeightReporter renderObject) =>
      renderObject.onHeight = onHeight;
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _told;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _told) return;
    _told = height;
    // After the frame: the screen may be rebuilt with it.
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

class _FloatingPill extends StatelessWidget {
  const _FloatingPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = active ? Colors.white : p.textBody;
    // Takes no more of the line than it needs, and wraps its label where that is not enough.
    return Flexible(
      child: TapArea(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Material(
          color: active ? AppColors.primary : p.surface.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(999),
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: iconColor ?? fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The listing at the foot of the map: chosen, with what the line to it says, or suggested, with a
/// button that chooses it.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.property,
    required this.route,
    required this.selected,
    required this.maxHeight,
    required this.onSelect,
    required this.onClose,
  });

  final Property property;
  final UniversityRoute route;
  final bool selected;
  final double maxHeight;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Large text takes the photo's room.
    final photo = !_largeText(context);
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photo) ...[
          NetImage(url: property.coverPhoto, width: 80, height: 80, radius: 12),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserText(property.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
              const SizedBox(height: 2),
              UserText(property.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.textSecondary)),
              const SizedBox(height: 4),
              PriceText(rent: property.monthlyRent, suffix: l.commonPerMonth),
              if (trustBadges(context, property) case final badges?)
                Padding(padding: const EdgeInsets.only(top: 4), child: badges),
            ],
          ),
        ),
        IconButton(
          tooltip: l.routeClose,
          onPressed: onClose,
          icon: Icon(Icons.close_rounded, size: 20, color: p.textSecondary),
        ),
      ],
    );
    return Container(
      key: const Key('map-preview'),
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      // Touches on the card stay off the map under it.
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 8),
              if (selected)
                RouteSummary(route: route, announce: true)
              else ...[
                Text(listingDistanceText(l, property, campus: route.university),
                    style: TextStyle(fontSize: 14, color: p.textBody)),
                if (route.drawable) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: onSelect,
                      style: TextButton.styleFrom(
                        backgroundColor: p.primarySoft,
                        foregroundColor: p.primaryText,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: Icon(Icons.straighten_rounded, size: 18, color: p.primaryText),
                      label: Text(l.routeShow,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    availabilityBadge(context, property.availability),
                    SmallButton(
                      label: l.commonViewDetails,
                      onPressed: () => openProperty(context, property.id),
                      background: AppColors.primary,
                      foreground: Colors.white,
                      radius: 10,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
