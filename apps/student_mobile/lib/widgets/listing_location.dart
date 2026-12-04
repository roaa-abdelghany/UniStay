import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../state/student_state.dart';
import 'university_route.dart';

/// The listing page's "Location on Map": a small map with the line from the university, drawn when
/// it is scrolled into view, and what the line says. A listing without a pin says why there is none.
class ListingLocationSection extends StatelessWidget {
  const ListingLocationSection({super.key, required this.property});

  final Property property;

  /// Opens the full map on this listing. Each opening is a new one, so that the map comes back to
  /// this listing even after another was chosen on it.
  void _openMap(BuildContext context) => context.go(
      '${StudentRoutes.map}?focus=${property.id}&at=${DateTime.now().microsecondsSinceEpoch}');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final search = context.watch<SearchCubit?>()?.state;
    final route = UniversityRoute.of(property,
        filters: search?.filters ?? FilterState.defaults,
        me: context.watch<SessionCubit>().state.profile);
    final at = route.to;

    final heading = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(l.detailLocation,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
    );

    if (at == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        // The distance is in the lines under the page's title.
        children: [heading, RouteSummary(route: route, distanceWithoutLine: false)],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The button moves under the heading where the two do not fit.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              heading,
              TextButton(
                onPressed: () => _openMap(context),
                child: Text(l.detailOpenMap, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        _OnceInView(
          // The streets are looked up only once the map is looked at.
          builder: (context, seen) => StreetRouteBuilder(
            route: seen ? route : null,
            builder: (context, found) {
              final shown = found ?? route;
              return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The button above says the same to screen readers.
              GestureDetector(
                excludeFromSemantics: true,
                behavior: HitTestBehavior.opaque,
                onTap: () => _openMap(context),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: route.drawable ? 220 : 128,
                    // The preview is not interactive: a tap opens the full map.
                    child: IgnorePointer(
                      child: UniMap(
                        center: at,
                        zoom: 14,
                        interactive: false,
                        route: seen ? shown.line(l) : null,
                        markers: [
                          UniMapMarker(
                            lat: at.lat,
                            lng: at.lng,
                            width: PriceTagPin.markerSize(context).width,
                            height: PriceTagPin.markerSize(context).height,
                            above: true,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: PriceTagPin(label: property.area, active: false),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              RouteSummary(route: shown, drawing: seen, distanceWithoutLine: false),
            ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Builds with false until the top part of itself has been scrolled into view, then with true for
/// good: what moves on the page starts where it can be seen.
class _OnceInView extends StatefulWidget {
  const _OnceInView({required this.builder});

  final Widget Function(BuildContext context, bool seen) builder;

  @override
  State<_OnceInView> createState() => _OnceInViewState();
}

class _OnceInViewState extends State<_OnceInView> {
  /// How much of it, from the top, must show.
  static const double _enough = 140;

  bool _seen = false;
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_lookSoon);
    _position = _seen ? null : Scrollable.maybeOf(context)?.position;
    _position?.addListener(_lookSoon);
    _lookSoon();
  }

  /// After the frame: a scroll is told before what it moved has been laid out.
  void _lookSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => _look());

  void _look() {
    if (!mounted || _seen) return;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable != null) {
      final box = context.findRenderObject();
      final view = scrollable.context.findRenderObject();
      if (box is! RenderBox || view is! RenderBox || !box.hasSize) return;
      if (box.localToGlobal(Offset.zero, ancestor: view).dy + _enough > view.size.height) return;
    }
    _position?.removeListener(_lookSoon);
    _position = null;
    setState(() => _seen = true);
  }

  @override
  void dispose() {
    _position?.removeListener(_lookSoon);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _seen);
}
