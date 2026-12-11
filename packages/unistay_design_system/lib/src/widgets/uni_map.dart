import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'layout.dart';
import 'motion.dart';
import 'uni_map_route.dart';

export 'uni_map_route.dart' show UniMapRoute, UniRoutePainter;

/// A pin on a [UniMap]: a position and the widget drawn there.
///
/// Apps use this instead of flutter_map types, so only this package depends on the map library.
class UniMapMarker {
  const UniMapMarker({
    required this.lat,
    required this.lng,
    required this.child,
    this.width = 80,
    this.height = 32,
    this.above = false,
    this.key,
  });

  final double lat;
  final double lng;
  final Widget child;
  final double width;
  final double height;

  /// The marker lies above the position instead of being centred on it. [child] is given all of the
  /// marker's room; a pin with a tail sits at the bottom of it.
  final bool above;

  /// Keeps the marker's state when the markers change order.
  final Key? key;
}

/// Moves a [UniMap]'s camera. Create one per map and call [dispose] when its owner is disposed.
class UniMapController {
  UniMapController() : map = MapController();

  /// The underlying controller; [UniMap] attaches to it.
  final MapController map;

  /// Pans to ([lat], [lng]) at [zoom].
  void move(double lat, double lng, double zoom) => map.move(LatLng(lat, lng), zoom);

  void dispose() => map.dispose();
}

/// OpenStreetMap tiles with markers, an optional line, and the required attribution.
///
/// [center] is only the first position; a change of [center] later moves the camera, except while
/// a [route] is shown, which the camera then frames.
class UniMap extends StatefulWidget {
  const UniMap({
    super.key,
    required this.center,
    this.zoom = 14,
    this.markers = const [],
    this.route,
    this.routePadding = EdgeInsets.zero,
    this.onTap,
    this.interactive = true,
    this.controller,
    this.tileProvider,
    this.attributionInset = 0,
    this.scrollWheelZoom = true,
    this.zoomInTooltip = 'Zoom in',
    this.zoomOutTooltip = 'Zoom out',
  });

  /// A line drawn with an animation (at once with reduced motion). When it appears or changes, the
  /// camera glides to where both its ends can be seen, unless the user is moving the map.
  final UniMapRoute? route;

  /// How much of the map's edges other things cover; the ends of [route] are framed clear of it.
  final EdgeInsets routePadding;

  /// When false, the mouse wheel scrolls the page instead of zooming the map (pinch and double-tap still
  /// zoom), and +/- buttons are shown so that wheel users can still zoom.
  final bool scrollWheelZoom;

  /// Tooltips of the +/- buttons (shown when [scrollWheelZoom] is false).
  final String zoomInTooltip;
  final String zoomOutTooltip;

  /// Lifts the map credit above anything drawn over the bottom of the map.
  final double attributionInset;

  /// Latitude and longitude in degrees.
  final ({double lat, double lng}) center;
  final double zoom;
  final List<UniMapMarker> markers;

  /// Called with the latitude and longitude of a tap on the map.
  final void Function(double lat, double lng)? onTap;

  /// When false, the user cannot pan or zoom (a preview).
  final bool interactive;
  final UniMapController? controller;

  /// Overrides the tile source; tests pass an in-memory provider so no network is used.
  final TileProvider? tileProvider;

  static const String tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String userAgentPackageName = 'app.unistay';
  static const String attributionText = '© OpenStreetMap contributors';

  /// How long the camera takes to glide to a new line.
  static const Duration cameraDuration = Duration(milliseconds: 700);

  /// The closest the camera comes to frame a short line.
  static const double routeMaxZoom = 16.5;

  /// Room around the ends of a line for what marks them: the pin stands above its end, the name of
  /// the start may lie under it (above the map credit), and both reach to the sides.
  static const EdgeInsets routeMargin = EdgeInsets.fromLTRB(64, 56, 64, 72);

  @override
  State<UniMap> createState() => _UniMapState();
}

class _UniMapState extends State<UniMap> with TickerProviderStateMixin {
  final MapController _ownMap = MapController();

  MapController get _map => widget.controller?.map ?? _ownMap;

  /// The line drawing, the rings at its end, the line before fading, and the camera on its way.
  late final AnimationController _draw;
  late final AnimationController _pulse;
  late final AnimationController _leave;
  late final AnimationController _glide;

  /// The line before this one, while it fades out.
  UniMapRoute? _leaving;

  /// Where the camera glides from and to.
  ({LatLng center, double zoom})? _glideFrom;
  ({LatLng center, double zoom})? _glideTo;

  /// Whether the system asks for no animation.
  bool _still = false;
  bool _started = false;

  /// Fingers (or buttons) down on the map, and whether the user has moved it since the line was set:
  /// the camera does not fight either.
  int _pointers = 0;
  bool _userMoved = false;

  @override
  void initState() {
    super.initState();
    _draw = AnimationController(vsync: this, duration: UniMapRoute.drawDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_still && widget.route != null) _pulse.forward(from: 0);
      });
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    _leave = AnimationController(vsync: this, duration: const Duration(milliseconds: 250))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) setState(() => _leaving = null);
      });
    _glide = AnimationController(vsync: this, duration: UniMap.cameraDuration)..addListener(_onGlide);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = reduceMotionOf(context);
    if (!_started) {
      _started = true;
      if (widget.route != null) _startLine();
    } else if (_still && widget.route != null) {
      _draw.value = 1;
      _pulse.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant UniMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final route = widget.route;
    final before = oldWidget.route;
    final changed = route == null ? before != null : !route.sameLine(before);
    if (changed) {
      if (before != null && !_still) {
        _leaving = before;
        _leave.forward(from: 0);
      } else {
        _leaving = null;
      }
      _userMoved = false;
      _glide.stop();
      if (route == null) {
        _draw.value = 0;
        _pulse.value = 0;
      } else {
        _startLine();
        _fitSoon();
      }
    } else if (route != null && widget.routePadding != oldWidget.routePadding) {
      _fitSoon();
    }
    if (route == null && oldWidget.center != widget.center) {
      _glide.stop();
      _map.move(LatLng(widget.center.lat, widget.center.lng), widget.zoom);
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    _pulse.dispose();
    _leave.dispose();
    _glide.dispose();
    _ownMap.dispose();
    super.dispose();
  }

  void _startLine() {
    _pulse.value = 0;
    if (_still) {
      _draw.value = 1;
    } else {
      _draw.forward(from: 0);
    }
  }

  void _fitSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitRoute();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Moves the camera to where both ends of the line are clear of [UniMap.routePadding].
  void _fitRoute() {
    final route = widget.route;
    if (route == null || _pointers > 0 || _userMoved) return;
    final camera = _map.camera;
    final size = camera.nonRotatedSize;
    if (size == MapCamera.kImpossibleSize || size.isEmpty) return;
    // The pin grows with the text.
    final margin = UniMap.routeMargin.copyWith(top: PriceTagPin.markerSize(context).height + 8);
    final wanted = widget.routePadding + margin;
    // A map mostly covered keeps a strip free: the padding gives way, in proportion.
    double share(double used, double room) => used <= 0 ? 1 : math.min(1, math.max(0, room - 64) / used);
    final across = share(wanted.horizontal, size.width);
    final down = share(wanted.vertical, size.height);
    final target = CameraFit.coordinates(
      coordinates: [
        for (final at in [route.from, ...route.path, route.to]) LatLng(at.lat, at.lng),
      ],
      padding: EdgeInsets.fromLTRB(wanted.left * across, wanted.top * down, wanted.right * across, wanted.bottom * down),
      maxZoom: UniMap.routeMaxZoom,
      minZoom: 3,
    ).fit(camera);
    if (_still) {
      _map.move(target.center, target.zoom);
      return;
    }
    _glideFrom = (center: camera.center, zoom: camera.zoom);
    _glideTo = (center: target.center, zoom: target.zoom);
    _glide.forward(from: 0);
  }

  void _onGlide() {
    final from = _glideFrom;
    final to = _glideTo;
    if (from == null || to == null) return;
    final t = Curves.easeInOutCubic.transform(_glide.value);
    double between(double a, double b) => a + (b - a) * t;
    _map.move(
      LatLng(between(from.center.latitude, to.center.latitude), between(from.center.longitude, to.center.longitude)),
      between(from.zoom, to.zoom),
    );
  }

  /// The user takes the camera.
  void _userTakes() {
    _userMoved = true;
    _glide.stop();
  }

  void _zoomBy(double delta) {
    _userTakes();
    final camera = _map.camera;
    _map.move(camera.center, (camera.zoom + delta).clamp(1.0, 18.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final map = _buildMap(onTap);
    if (widget.scrollWheelZoom || !widget.interactive) return map;
    return Stack(
      children: [
        map,
        Positioned(
          top: 8,
          right: 8,
          child: Material(
            color: Colors.white,
            elevation: 2,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: widget.zoomInTooltip,
                  onPressed: () => _zoomBy(1),
                ),
                IconButton(
                  icon: const Icon(Icons.remove),
                  tooltip: widget.zoomOutTooltip,
                  onPressed: () => _zoomBy(-1),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMap(void Function(double lat, double lng)? onTap) {
    final route = widget.route;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: LatLng(widget.center.lat, widget.center.lng),
        initialZoom: widget.zoom,
        interactionOptions: InteractionOptions(
          flags: !widget.interactive
              ? InteractiveFlag.none
              : widget.scrollWheelZoom
                  ? InteractiveFlag.all
                  : InteractiveFlag.all & ~InteractiveFlag.scrollWheelZoom,
        ),
        onTap: onTap == null ? null : (_, point) => onTap(point.latitude, point.longitude),
        onMapReady: _fitSoon,
        onPointerDown: (_, __) {
          _pointers++;
          _userTakes();
        },
        onPointerUp: (_, __) => _pointers = math.max(0, _pointers - 1),
        onPointerCancel: (_, __) => _pointers = math.max(0, _pointers - 1),
        // The wheel, which puts no pointer down.
        onPositionChanged: (_, byUser) {
          if (byUser) _userTakes();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: UniMap.tileUrlTemplate,
          userAgentPackageName: UniMap.userAgentPackageName,
          tileProvider: widget.tileProvider,
        ),
        if (route != null || _leaving != null)
          UniRouteLineLayer(route: route, leaving: _leaving, draw: _draw, pulse: _pulse, leave: _leave),
        if (widget.markers.isNotEmpty)
          MarkerLayer(
            markers: [
              for (final m in widget.markers)
                Marker(
                  key: m.key,
                  point: LatLng(m.lat, m.lng),
                  width: m.width,
                  height: m.height,
                  alignment: m.above ? Alignment.topCenter : Alignment.center,
                  child: m.child,
                ),
            ],
          ),
        if (route != null) UniRouteLabelLayer(route: route, draw: _draw),
        // Always visible, as the OpenStreetMap tile usage policy asks.
        Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.attributionInset),
            // Very large text would cover the map it credits.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: const ColoredBox(
                color: Color(0xCCFFFFFF),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  child: Text(
                    UniMap.attributionText,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 12, color: Color(0xFF334155)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
