import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/student_state.dart';

/// The way from a university to a listing, and the numbers told with it: along streets when that
/// way is known ([street]), and otherwise the direct line, with the numbers of the helpers the
/// listing cards and pages use.
class UniversityRoute {
  const UniversityRoute._(this.property, this.university, this.from, this.directKm,
      {this.street, this.finding = false});

  /// To [property] from the university chosen in the search, else the student's own, else the one
  /// the listing is listed for.
  factory UniversityRoute.of(Property property, {required FilterState filters, UserProfile? me}) {
    final university = filters.measureCampus ?? campusOf(me) ?? property.university;
    return UniversityRoute._(
        property, university, Catalog.locationOf(university), property.distanceTo(university));
  }

  final Property property;
  final String university;

  /// The university's position, when it is a known one.
  final ({double lat, double lng})? from;

  /// The distance every card and page shows for this pair; null when it cannot be known.
  final double? directKm;

  /// The way along streets, once it is known.
  final StreetRoute? street;

  /// The way along streets is being looked for: no line is drawn yet.
  final bool finding;

  /// The distance this route tells: along streets when it follows them.
  double? get km => street?.km ?? directKm;

  /// This route following [street], or looking for it, or neither.
  UniversityRoute following(StreetRoute? street, {bool finding = false}) =>
      UniversityRoute._(property, university, from, directKm, street: street, finding: finding);

  ({double lat, double lng})? get to {
    final lat = property.lat, lng = property.lng;
    return lat == null || lng == null ? null : (lat: lat, lng: lng);
  }

  /// Whether there are two ends to draw a line between.
  bool get drawable => from != null && to != null && km != null;

  /// The distance when [progress] of the line is drawn, with the decimals cards show.
  String _kmAt(double progress) => progress >= 1 ? formatKm(km!) : (km! * progress).toStringAsFixed(1);

  /// The walking time when [progress] of the line is drawn; null when it is too far to walk.
  int? _minutesAt(double progress) {
    final minutes = street == null ? shownWalkingMinutes(km!) : shownRouteMinutes(km!);
    if (minutes == null || progress >= 1) return minutes;
    return math.max(1, (minutes * progress).round());
  }

  /// The walking time of the whole way in words, or null when it is too far to walk.
  String? walkText(AppLocalizations l) => switch (_minutesAt(1)) { final m? => l.walkAbout(m), _ => null };

  /// What the map writes beside the line; the words of [distanceText] once a direct line is drawn.
  String badge(AppLocalizations l, double progress) {
    if (progress >= 1 && street == null) return distanceText(l, km!);
    final minutes = _minutesAt(progress);
    return [l.commonDistanceKm(_kmAt(progress)), if (minutes != null) l.walkAbout(minutes)].join(' · ');
  }

  /// The line to hand to the map, or null when there is none to draw.
  UniMapRoute? line(AppLocalizations l) => drawable && !finding
      ? UniMapRoute(
          from: from!,
          to: to!,
          path: street?.points ?? const [],
          fromLabel: shortUniversityLabel(l, university),
          badge: (progress) => badge(l, progress),
        )
      : null;
}

/// Looks for the way along streets of [route] and builds with the route as it then stands: finding,
/// following the streets, or, when none can be had, direct. Without a route to draw, or where
/// routes are not wired up, it builds with [route] as it is.
class StreetRouteBuilder extends StatefulWidget {
  const StreetRouteBuilder({super.key, required this.route, required this.builder});

  final UniversityRoute? route;
  final Widget Function(BuildContext context, UniversityRoute? route) builder;

  @override
  State<StreetRouteBuilder> createState() => _StreetRouteBuilderState();
}

class _StreetRouteBuilderState extends State<StreetRouteBuilder> {
  /// What is being, or was, looked for.
  String? _asked;
  StreetRoute? _street;
  bool _finding = false;

  static String? _question(UniversityRoute? route) =>
      route == null || !route.drawable ? null : '${route.property.id}|${route.university}|${route.to}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(covariant StreetRouteBuilder old) {
    super.didUpdateWidget(old);
    _look();
  }

  void _look() {
    final route = widget.route;
    final question = _question(route);
    if (question == _asked) return;
    _asked = question;
    _street = null;
    _finding = false;
    final routes = context.read<UniStayServices?>()?.routes;
    if (question == null || routes == null) return;
    _street = routes.known(route!.property, route.university);
    if (_street != null) return;
    _finding = true;
    routes.walking(route.property, route.university).then((street) {
      // Another listing may have been chosen meanwhile.
      if (!mounted || _asked != question) return;
      setState(() {
        _street = street;
        _finding = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.route?.following(_street, finding: _finding));
}

/// What a [UniversityRoute] says: the university, the distance and the walking time, counting up as
/// the line draws, or why no line is drawn.
class RouteSummary extends StatelessWidget {
  const RouteSummary(
      {super.key, required this.route, this.drawing = true, this.announce = false, this.distanceWithoutLine = true});

  final UniversityRoute route;

  /// False while the line has not started: the numbers wait for it.
  final bool drawing;

  /// Read out by a screen reader when it changes, as after a pin is chosen.
  final bool announce;

  /// Whether the distance, where it is still known, is told when no line can be drawn. False where
  /// it stands nearby already.
  final bool distanceWithoutLine;

  @override
  Widget build(BuildContext context) {
    if (!route.drawable) return _NoLine(route: route, distance: distanceWithoutLine);
    final p = context.palette;
    final l = context.l10n;
    final km = formatKm(route.km!);
    final campus = universityLabel(l, route.university);
    final title = context.inSentence(route.property.title);
    final walk = route.walkText(l) ?? l.routeTooFar;
    final street = route.street != null;
    final summary = Semantics(
      container: true,
      liveRegion: announce,
      label: route.finding
          ? l.routeFinding
          : street
              ? l.routeStreetSemantics(campus, title, km, walk)
              : l.routeSemantics(campus, title, km, walk),
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.primarySoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primary, AppColors.navy],
                      ),
                    ),
                    child: const Icon(Icons.school_rounded, size: 15, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l.routeFrom(campus),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  ),
                  // Room for the button laid over this corner.
                  if (street) const SizedBox(width: 36),
                ],
              ),
              const SizedBox(height: 8),
              if (route.finding)
                Row(
                  key: const Key('route-finding'),
                  children: [
                    const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l.routeFinding, style: TextStyle(fontSize: 14, color: p.textBody)),
                    ),
                  ],
                )
              else
                TweenAnimationBuilder<double>(
                // Another line counts from the start again.
                key: ValueKey((route.from, route.to, street, drawing)),
                tween: Tween(begin: 0, end: drawing ? 1 : 0),
                duration: motionDuration(context, UniMapRoute.drawDuration),
                curve: UniMapRoute.drawCurve,
                builder: (context, progress, _) {
                  final minutes = route._minutesAt(progress);
                  return Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Figure(
                        key: const Key('route-distance'),
                        icon: Icons.straighten_rounded,
                        text: l.routeAboutKm(route._kmAt(progress)),
                        large: true,
                      ),
                      _Figure(
                        key: const Key('route-walk'),
                        icon: minutes == null ? Icons.do_not_step_rounded : Icons.directions_walk_rounded,
                        text: minutes == null ? l.routeTooFar : l.walkAbout(minutes),
                      ),
                    ],
                  );
                },
              ),
              if (!route.finding) ...[
                const SizedBox(height: 6),
                Text(street ? l.routeStreetNote : l.routeDirectNote,
                    style: TextStyle(fontSize: 12, color: p.textBody)),
              ],
            ],
          ),
        ),
      ),
    );
    if (!street) return summary;
    // The routing service asks for a way to correct the map beside its routes.
    return Stack(
      children: [
        summary,
        PositionedDirectional(
          top: 2,
          end: 2,
          child: IconButton(
            key: const Key('route-fix-map'),
            tooltip: l.routeFixMap,
            icon: Icon(Icons.flag_outlined, size: 18, color: p.textSecondary),
            onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/fixthemap'),
                mode: LaunchMode.externalApplication),
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({super.key, required this.icon, required this.text, this.large = false});

  final IconData icon;
  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: p.primaryText),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: large ? 18 : 14,
              fontWeight: large ? FontWeight.w800 : FontWeight.w700,
              color: p.textPrimary,
              // Digits of one width, so that counting does not shake the line.
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Why nothing is drawn, with the distance where it is still known.
class _NoLine extends StatelessWidget {
  const _NoLine({required this.route, required this.distance});

  final UniversityRoute route;
  final bool distance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final noPin = route.to == null;
    return MergeSemantics(
      child: Container(
        key: const Key('route-none'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.borderStrong),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.location_off_outlined, size: 18, color: p.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(noPin ? l.routeNoPin : l.routeNoCampus(universityLabel(l, route.university)),
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
                  if (distance) ...[
                    const SizedBox(height: 2),
                    Text(listingDistanceText(l, route.property, campus: route.university),
                        style: TextStyle(fontSize: 14, color: p.textBody)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
