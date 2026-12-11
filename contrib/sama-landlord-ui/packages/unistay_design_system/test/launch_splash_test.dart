// The animated start: its timing, the tap that skips it, reduced motion, what a screen reader hears,
// how it arrives on the first screen, and that it plays once.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

const _mark = ValueKey('splash-mark');
const _frame = Duration(milliseconds: 16);
const _tagline = 'Find a home';

/// The app under the splash, which a test makes ready.
class _Host extends StatelessWidget {
  const _Host({
    required this.ready,
    this.controller,
    this.reduced = false,
    this.anchored = false,
    this.brand = SplashBrand.student,
    this.dark = false,
  });

  final bool ready;
  final LaunchSplashController? controller;
  final bool reduced;

  /// Whether the first screen has a logo for the splash to travel to.
  final bool anchored;
  final SplashBrand brand;
  final bool dark;

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: LaunchSplash(
            brand: brand,
            title: 'UniStay',
            tagline: _tagline,
            ready: ready,
            controller: controller,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: Column(
            children: [
              if (anchored) ...const [
                SizedBox(height: 40),
                SplashAnchor(slot: SplashSlot.logo, child: UniStayLogo(size: LogoSize.lg)),
                SplashAnchor(slot: SplashSlot.tagline, child: Text(_tagline)),
              ],
              const Text('First screen'),
              TextButton(onPressed: () {}, child: const Text('Get started')),
            ],
          ),
        ),
      );
}

UniStayLogoPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(_mark)).painter! as UniStayLogoPainter;

bool _showing(WidgetTester tester) => find.byKey(_mark).evaluate().isNotEmpty;

/// The first frame, in which the clock starts.
Future<void> _start(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(app);
  await tester.pump();
}

/// Frame by frame, [milliseconds] long.
Future<void> _run(WidgetTester tester, int milliseconds) async {
  for (var left = milliseconds; left > 0; left -= _frame.inMilliseconds) {
    await tester.pump(Duration(milliseconds: left < _frame.inMilliseconds ? left : _frame.inMilliseconds));
  }
}

double _opacityOfAnchor(WidgetTester tester, Finder child) => tester
    .widget<Opacity>(find.ancestor(of: child, matching: find.byType(Opacity)).first)
    .opacity;

void main() {
  test('the sequence lasts about two seconds', () {
    // The mark is built faster than its own timeline (LogoTimeline.total), and then stays for a moment.
    expect(LaunchSplash.sequence.inMilliseconds, inInclusiveRange(1200, 1800));
    expect(LaunchSplash.finishedHold.inMilliseconds, inInclusiveRange(800, 1500));
  });

  testWidgets('an app ready at once still gets the whole sequence, then the splash leaves', (tester) async {
    await _start(tester, const _Host(ready: true));
    expect(_painter(tester).progress, 0);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(_painter(tester).progress, closeTo(1000 / LaunchSplash.sequence.inMilliseconds, 0.01));
    await tester.pump(const Duration(milliseconds: 1060));
    expect(_painter(tester).progress, lessThan(1));

    await _run(tester, 40 + 100);
    // Leaving: the first screen can already be used.
    expect(_showing(tester), isTrue);
    expect(
        tester
            .widgetList<IgnorePointer>(find.ancestor(of: find.byKey(_mark), matching: find.byType(IgnorePointer)))
            .any((w) => w.ignoring),
        isTrue);

    await _run(tester, LaunchSplash.fade.inMilliseconds);
    expect(_showing(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('an app ready later is waited for with a swaying tassel, and left for at once', (tester) async {
    await _start(tester, const _Host(ready: false));
    await tester.pump(LaunchSplash.sequence + LaunchSplash.finishedHold);
    await tester.pump(_frame);
    expect(_painter(tester).progress, 1);

    final sways = <double>[];
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      sways.add(_painter(tester).sway);
    }
    expect(sways.toSet().length, greaterThan(5));
    // Outwards only, never into the pin, and gently.
    expect(sways, everyElement(inInclusiveRange(-0.25, 0.0)));
    expect(_showing(tester), isTrue);

    await tester.pumpWidget(const _Host(ready: true));
    await _run(tester, LaunchSplash.fade.inMilliseconds + 80);
    expect(_showing(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a tap skips to the end of the sequence', (tester) async {
    await _start(tester, const _Host(ready: true));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tapAt(const Offset(200, 200));
    await tester.pump();
    expect(_painter(tester).progress, 1);

    await _run(tester, LaunchSplash.fade.inMilliseconds + 80);
    expect(_showing(tester), isFalse);
  });

  testWidgets('a tap while the app is still starting shows the finished logo until it is ready', (tester) async {
    await _start(tester, const _Host(ready: false));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(200, 200));
    await _run(tester, 1000);
    expect(_painter(tester).progress, 1);
    expect(_showing(tester), isTrue);

    await tester.pumpWidget(const _Host(ready: true));
    await _run(tester, LaunchSplash.fade.inMilliseconds + 80);
    expect(_showing(tester), isFalse);
  });

  testWidgets('a tap does not reach the screen beneath', (tester) async {
    var pressed = 0;
    await _start(
      tester,
      MaterialApp(
        builder: (context, child) => LaunchSplash(
            brand: SplashBrand.student, title: 'UniStay', tagline: _tagline, ready: false, child: child!),
        home: Scaffold(
          body: SizedBox.expand(child: TextButton(onPressed: () => pressed++, child: const Text('Under'))),
        ),
      ),
    );
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(pressed, 0);
  });

  testWidgets('reduced motion shows the finished logo briefly, and nothing moves', (tester) async {
    await _start(tester, const _Host(ready: true, reduced: true, anchored: true));
    expect(_painter(tester).progress, 1);
    expect(_painter(tester).sway, 0);
    final at = tester.getRect(find.byKey(_mark));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pump(LaunchSplash.reducedHold - const Duration(milliseconds: 20));
    expect(tester.getRect(find.byKey(_mark)), at);

    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(_showing(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion waits for a late app without moving', (tester) async {
    await _start(tester, const _Host(ready: false, reduced: true));
    await tester.pump(const Duration(seconds: 5));
    expect(_painter(tester).sway, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(const _Host(ready: true, reduced: true));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(_showing(tester), isFalse);
  });

  testWidgets('hurried, it leaves as soon as the app is ready', (tester) async {
    final controller = LaunchSplashController();
    addTearDown(controller.dispose);
    await _start(tester, _Host(ready: false, controller: controller, anchored: true));
    await tester.pump(const Duration(milliseconds: 200));

    controller.hurry();
    await _run(tester, 100);
    expect(_showing(tester), isTrue, reason: 'there is nothing to show yet');

    await tester.pumpWidget(_Host(ready: true, controller: controller, anchored: true));
    await _run(tester, LaunchSplash.hurriedFade.inMilliseconds + 80);
    expect(_showing(tester), isFalse);
  });

  testWidgets('a screen reader hears the name once, and nothing of the screen beneath', (tester) async {
    final semantics = tester.ensureSemantics();
    await _start(tester, const _Host(ready: true, anchored: true));
    await tester.pump(const Duration(milliseconds: 1900));

    List<String> labels() => [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            if (node.label.isNotEmpty) node.label,
        ];

    expect(labels(), ['UniStay']);

    await _run(tester, 1400);
    expect(_showing(tester), isFalse);
    expect(labels(), containsAll(['First screen', 'Get started']));
    semantics.dispose();
  });

  for (final (brand, dark) in [
    (SplashBrand.student, false),
    (SplashBrand.student, true),
    (SplashBrand.landlord, false),
    (SplashBrand.landlord, true),
  ]) {
    testWidgets('the logo travels to its place on the first screen (${brand.name}, ${dark ? 'dark' : 'light'})',
        (tester) async {
      await _start(tester, _Host(ready: true, anchored: true, brand: brand, dark: dark));
      final logo = find.byType(UniStayLogo);
      expect(_opacityOfAnchor(tester, logo), 1);
      await tester.pump(LaunchSplash.sequence + LaunchSplash.finishedHold);
      await _run(tester, 32);
      final from = tester.getRect(find.byKey(_mark).first);

      await _run(tester, 100);
      // Hidden while the splash is on its way, so that there are never two.
      expect(_opacityOfAnchor(tester, logo), 0);

      // The last frame before it hands over.
      await tester.pump(LaunchSplash.travel - const Duration(milliseconds: 100 + 18));
      final arrived = tester.getRect(find.byKey(_mark).first);
      final place = tester.getRect(find.descendant(of: logo, matching: find.byType(CustomPaint)));
      expect(arrived.center.dx, closeTo(place.center.dx, 1));
      expect(arrived.center.dy, closeTo(place.center.dy, 1.5));
      expect(arrived.width, closeTo(place.width, 1));
      expect((from.center - place.center).distance, greaterThan(100));
      // What arrives is drawn in the first screen's colours.
      expect(_painter(tester).palette, LogoPalette.normal);

      await _run(tester, 80);
      expect(_showing(tester), isFalse);
      expect(_opacityOfAnchor(tester, logo), 1);
    });
  }

  testWidgets('a first screen that is covered on the way ends the splash', (tester) async {
    await _start(tester, const _Host(ready: true, anchored: true));
    await tester.pump(LaunchSplash.sequence + LaunchSplash.finishedHold);
    await _run(tester, 150);
    expect(_showing(tester), isTrue);

    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Elsewhere'))),
        );
    await tester.pump();
    await tester.pump(_frame);
    await tester.pump(_frame);
    expect(_showing(tester), isFalse);
  });

  testWidgets('it plays once: never again on navigation, or when the app starts over', (tester) async {
    await _start(tester, const _Host(ready: true, anchored: true));
    await tester.pumpAndSettle();
    expect(_showing(tester), isFalse);

    for (final ready in [false, true]) {
      await tester.pumpWidget(_Host(ready: ready, anchored: true, dark: !ready));
      await tester.pumpAndSettle();
      expect(_showing(tester), isFalse);
    }
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Elsewhere'))));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(_showing(tester), isFalse);
    expect(_opacityOfAnchor(tester, find.byType(UniStayLogo)), 1);
  });

  for (final reduced in [false, true]) {
    testWidgets('leaves status bar icons that show on the first screen${reduced ? ', with reduced motion' : ''}',
        (tester) async {
      // The landlord splash is dark enough for light icons; the light first screen needs dark ones.
      await _start(tester, _Host(ready: false, reduced: reduced, brand: SplashBrand.landlord));
      await tester.pump(const Duration(milliseconds: 100));
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);

      await tester.pumpWidget(_Host(ready: true, reduced: reduced, brand: SplashBrand.landlord));
      await tester.pump(LaunchSplash.sequence + LaunchSplash.finishedHold);
      await tester.pumpAndSettle();
      expect(_showing(tester), isFalse);
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    });
  }

  testWidgets('without a splash above it, an anchor is only its child', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: SplashAnchor(slot: SplashSlot.logo, child: UniStayLogo(size: LogoSize.lg))));
    expect(find.descendant(of: find.byType(SplashAnchor), matching: find.byType(Opacity)), findsNothing);
  });

  testWidgets('it fits a small screen with large text, and a short wide one', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (size, scale) in [(const Size(320, 480), 2.0), (const Size(640, 320), 1.3)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const SizedBox());
      await _start(
        tester,
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: LaunchSplash(
              brand: SplashBrand.student,
              title: 'UniStay',
              tagline: 'Find your next student home, near your university.',
              ready: false,
              child: child!,
            ),
          ),
          home: const SizedBox(),
        ),
      );
      await tester.pump(LaunchSplash.sequence + LaunchSplash.finishedHold + const Duration(milliseconds: 100));
      await tester.pump(_frame);
      final screen = Offset.zero & size;
      for (final found in [find.byKey(_mark), find.text('UniStay'), find.textContaining('student home')]) {
        final rect = tester.getRect(found);
        expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight), isTrue, reason: '$size $rect');
      }
      expect(tester.takeException(), isNull);
    }
  });

  group('launch screens', () {
    String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

    for (final (app, brand) in [
      ('student_mobile', SplashBrand.student),
      ('landlord_mobile', SplashBrand.landlord),
      ('admin_web_dashboard', SplashBrand.admin),
    ]) {
      test('$app: the web launch screen is the colour the animation starts on, with no picture', () {
        final page = File('../../apps/$app/web/index.html').readAsStringSync();
        expect(page, contains('<div id="splash"></div>'));
        expect(page, contains('html, body { background: ${hex(brand.light)}; }'));
        expect(page, matches(RegExp('#splash \\{[^}]*background: ${hex(brand.light)};')));
      });

      if (brand == SplashBrand.admin) continue;

      test('$app: the native launch screens are that colour, with no picture', () {
        final main = '../../apps/$app/android/app/src/main';
        expect(File('$main/res/values/ic_launcher_colors.xml').readAsStringSync(), contains(hex(brand.light)));
        for (final folder in ['drawable', 'drawable-v21']) {
          final launch = File('$main/res/$folder/launch_background.xml').readAsStringSync();
          expect(launch, contains('@color/ic_launcher_background'));
          expect(launch, isNot(contains('<bitmap')));
        }
        // Android 12 draws the app icon on its own splash unless it is told to draw nothing.
        for (final folder in ['values-v31', 'values-night-v31']) {
          expect(
              File('$main/res/$folder/styles.xml').readAsStringSync(),
              contains('<item name="android:windowSplashScreenAnimatedIcon">@android:color/transparent</item>'));
        }
        final board = File('../../apps/$app/ios/Runner/Base.lproj/LaunchScreen.storyboard').readAsStringSync();
        expect(board, isNot(contains('imageView')));
        final colour = RegExp(r'key="backgroundColor" red="([\d.]+)" green="([\d.]+)" blue="([\d.]+)"')
            .firstMatch(board)!;
        expect(
            Color.fromARGB(255, (double.parse(colour[1]!) * 255).round(), (double.parse(colour[2]!) * 255).round(),
                (double.parse(colour[3]!) * 255).round()),
            brand.light);
      });
    }
  });
}
