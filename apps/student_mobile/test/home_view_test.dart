import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/home_game/home_map.dart';
import 'package:student_mobile/home_game/home_view.dart';

List<HomeMember> members({HomeStatus me = HomeStatus.home, HomeStatus omar = HomeStatus.cooking}) => [
      HomeMember(id: 'a', name: 'Sara', status: me, me: true),
      HomeMember(id: 'b', name: 'Omar', status: omar),
      const HomeMember(id: 'c', name: 'Mona', status: HomeStatus.cleaning),
    ];

Widget app(List<HomeMember> list, {bool still = false}) => MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: RepaintBoundary(key: const Key('shot'), child: HomeView(members: list, semanticLabel: 'Home')),
            ),
          ),
        ),
      ),
    );

HomeViewState state(WidgetTester tester) => tester.state<HomeViewState>(find.byType(HomeView));

void main() {
  test('every way goes through doors and never through a wall', () {
    final spots = [
      for (final status in HomeStatus.values)
        for (var turn = 0; turn < 8; turn++)
          if (spotFor(status, turn) case final spot?) spot,
      entrance,
    ];
    for (final from in spots) {
      for (final to in spots) {
        var at = from;
        for (final point in routeBetween(from, to)) {
          for (var t = 0.0; t <= 1; t += 0.02) {
            final p = Offset.lerp(at, point, t)!;
            final inVerticalDoor = (p.dy >= 50 && p.dy <= 62) || (p.dy >= 110 && p.dy <= 124);
            final inHorizontalDoor = (p.dx >= 28 && p.dx <= 44) || (p.dx >= 114 && p.dx <= 132);
            if (p.dx > 77 && p.dx < 83) expect(inVerticalDoor, isTrue, reason: '$from to $to at $p');
            if (p.dy > 89 && p.dy < 95) expect(inHorizontalDoor, isTrue, reason: '$from to $to at $p');
          }
          at = point;
        }
        expect(at, to);
      }
    }
  });

  testWidgets('members start at their status spot and nothing moves', (tester) async {
    await tester.pumpWidget(app(members()));
    expect(state(tester).positionOf('b'), spotFor(HomeStatus.cooking, 0));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a new status is walked to, then the frames stop', (tester) async {
    await tester.pumpWidget(app(members()));
    await tester.pumpWidget(app(members(omar: HomeStatus.studying)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state(tester).positionOf('b'), isNot(spotFor(HomeStatus.studying, 0)));
    await tester.pumpAndSettle(const Duration(milliseconds: 40));
    expect(state(tester).positionOf('b'), spotFor(HomeStatus.studying, 0));
  });

  testWidgets('a tap walks me there, and only me', (tester) async {
    await tester.pumpWidget(app(members()));
    final before = state(tester).positionOf('b');
    final corner = tester.getTopLeft(find.byType(HomeView));
    await tester.tapAt(corner + const Offset(240, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 40));
    expect(state(tester).positionOf('a'), const Offset(120, 50));
    expect(state(tester).positionOf('b'), before);
  });

  testWidgets('a tap on the fridge walks me to it and then opens it', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: HomeView(members: members(), semanticLabel: 'Home', onFridge: () => opened++),
          ),
        ),
      ),
    ));
    final corner = tester.getTopLeft(find.byType(HomeView));
    await tester.tapAt(corner + const Offset(36, 44));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opened, 0);
    await tester.pumpAndSettle(const Duration(milliseconds: 40));
    expect(state(tester).positionOf('a'), fridgeFront);
    expect(opened, 1);
  });

  testWidgets('someone away is not shown, and comes in by the door', (tester) async {
    await tester.pumpWidget(app(members(omar: HomeStatus.away)));
    expect(state(tester).positionOf('b'), isNull);
    await tester.pumpWidget(app(members()));
    expect(state(tester).positionOf('b'), entrance);
    await tester.pumpAndSettle(const Duration(milliseconds: 40));
    expect(state(tester).positionOf('b'), spotFor(HomeStatus.cooking, 0));
  });

  testWidgets('with reduced motion members are simply there', (tester) async {
    await tester.pumpWidget(app(members(), still: true));
    await tester.pumpWidget(app(members(omar: HomeStatus.studying), still: true));
    expect(state(tester).positionOf('b'), spotFor(HomeStatus.studying, 0));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
