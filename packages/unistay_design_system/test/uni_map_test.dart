import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// A 1x1 transparent PNG, so tiles load from memory instead of the network.
final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

class _MemoryTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(_png);
}

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: SizedBox(width: 400, height: 300, child: child)),
    );

void main() {
  const campus = (lat: 29.9770, lng: 30.9480);

  testWidgets('shows the OpenStreetMap attribution and every marker', (tester) async {
    await tester.pumpWidget(_host(UniMap(
      center: campus,
      tileProvider: _MemoryTiles(),
      markers: const [
        UniMapMarker(lat: 29.98, lng: 30.95, child: Text('EGP 3.8K')),
        UniMapMarker(lat: 29.97, lng: 30.94, child: Text('EGP 4.1K')),
      ],
    )));
    await tester.pump();

    expect(find.text(UniMap.attributionText), findsOneWidget);
    expect(find.text('EGP 3.8K'), findsOneWidget);
    expect(find.text('EGP 4.1K'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves the camera when the center changes', (tester) async {
    final controller = UniMapController();
    addTearDown(controller.dispose);
    var center = campus;
    late StateSetter setState;

    await tester.pumpWidget(_host(StatefulBuilder(builder: (context, set) {
      setState = set;
      return UniMap(center: center, controller: controller, tileProvider: _MemoryTiles());
    })));
    await tester.pump();

    setState(() => center = (lat: 7.3040, lng: 5.1370));
    await tester.pump();

    expect(controller.map.camera.center.latitude, closeTo(7.3040, 0.0001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a non-interactive map ignores gestures', (tester) async {
    await tester.pumpWidget(_host(UniMap(
      center: campus,
      interactive: false,
      tileProvider: _MemoryTiles(),
    )));
    await tester.pump();

    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.options.interactionOptions.flags, InteractiveFlag.none);
  });

  testWidgets('with the wheel scrolling the page, the map keeps pinch and double-tap zoom and shows +/- buttons', (tester) async {
    final controller = UniMapController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(UniMap(
      center: campus,
      controller: controller,
      scrollWheelZoom: false,
      tileProvider: _MemoryTiles(),
    )));
    await tester.pump();

    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    final flags = map.options.interactionOptions.flags;
    expect(InteractiveFlag.hasScrollWheelZoom(flags), isFalse);
    expect(InteractiveFlag.hasFlag(flags, InteractiveFlag.pinchZoom), isTrue);
    expect(InteractiveFlag.hasFlag(flags, InteractiveFlag.doubleTapZoom), isTrue);

    final zoomIn = find.byTooltip('Zoom in');
    expect(zoomIn, findsOneWidget);
    final before = controller.map.camera.zoom;
    await tester.tap(zoomIn);
    await tester.pump();
    expect(controller.map.camera.zoom, closeTo(before + 1, 0.001));
    expect(find.byTooltip('Zoom out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('by default the wheel zooms and no +/- buttons are added', (tester) async {
    await tester.pumpWidget(_host(UniMap(center: campus, tileProvider: _MemoryTiles())));
    await tester.pump();

    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(InteractiveFlag.hasScrollWheelZoom(map.options.interactionOptions.flags), isTrue);
    expect(find.byTooltip('Zoom in'), findsNothing);
  });
  group('a direct line', () {
    const room = (lat: 29.9830, lng: 30.9520);
    final line = find.byKey(const Key('uni-route-line'));

    UniRoutePainter painter(WidgetTester tester) =>
        tester.widget<CustomPaint>(line).painter! as UniRoutePainter;

    Widget map(UniMapRoute? route, {UniMapController? controller, EdgeInsets padding = EdgeInsets.zero}) => _host(
        UniMap(
            center: campus,
            route: route,
            routePadding: padding,
            controller: controller,
            tileProvider: _MemoryTiles()));

    testWidgets('draws from its start, is not drawn again unchanged, and goes when removed', (tester) async {
      await tester.pumpWidget(map(const UniMapRoute(from: campus, to: room, fromLabel: 'University')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(painter(tester).progress, inExclusiveRange(0, 1));
      expect(find.text('University'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(painter(tester).progress, 1);

      // New words for the same line.
      await tester.pumpWidget(map(const UniMapRoute(from: campus, to: room, fromLabel: 'Campus')));
      await tester.pump();
      expect(painter(tester).progress, 1);

      await tester.pumpWidget(map(null));
      await tester.pump(const Duration(milliseconds: 100));
      // On its way out.
      expect(find.byType(CustomPaint).evaluate().where((e) => (e.widget as CustomPaint).painter is UniRoutePainter),
          hasLength(1));
      await tester.pumpAndSettle();
      expect(find.byType(CustomPaint).evaluate().where((e) => (e.widget as CustomPaint).painter is UniRoutePainter),
          isEmpty);
      expect(find.text('Campus'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final (name, to, padding) in [
      ('ends in the same place', campus, EdgeInsets.zero),
      ('more covered than the map is large', room, const EdgeInsets.symmetric(vertical: 400, horizontal: 500)),
    ]) {
      testWidgets('frames a line with $name', (tester) async {
        final controller = UniMapController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(map(UniMapRoute(from: campus, to: to, fromLabel: 'University'),
            controller: controller, padding: padding));
        await tester.pumpAndSettle();

        final camera = controller.map.camera;
        expect(camera.zoom.isFinite, isTrue);
        expect(camera.zoom, lessThanOrEqualTo(UniMap.routeMaxZoom));
        expect(camera.center.latitude, closeTo(campus.lat, 0.1));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
