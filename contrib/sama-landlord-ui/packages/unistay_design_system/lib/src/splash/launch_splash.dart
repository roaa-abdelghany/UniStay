import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../painters/logo.dart';
import '../tokens/colors.dart';
import '../widgets/motion.dart';

/// How each app's launch looks: students the blue logo on white, landlords the white logo on blue,
/// administrators the white logo on dark slate, as their icons are.
///
/// [light] is also the colour of the native and web launch screens, which hand over to the animation:
/// `res/values/ic_launcher_colors.xml` (Android), `LaunchScreen.storyboard` (iOS) and `web/index.html`.
enum SplashBrand {
  student(light: Colors.white, dark: AppColors.slate950),
  landlord(light: AppColors.primary, dark: Color(0xFF0A2552), inverted: true),
  admin(light: AppColors.slate900, dark: AppColors.slate950, inverted: true);

  const SplashBrand({required this.light, required this.dark, this.inverted = false});

  final Color light;
  final Color dark;
  final bool inverted;
}

/// Lets the app end its launch animation early.
class LaunchSplashController extends ChangeNotifier {
  bool _hurried = false;

  /// Whether the app was asked to be somewhere: the splash then leaves as soon as it can.
  bool get hurried => _hurried;

  /// For a tapped notification: the splash no longer finishes its sequence.
  void hurry() {
    if (_hurried) return;
    _hurried = true;
    notifyListeners();
  }
}

/// Status bar icons that can be seen on [background].
SystemUiOverlayStyle _statusBarOn(Color background) {
  final dark = ThemeData.estimateBrightnessForColor(background) == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
  );
}

/// The parts of the splash that can come to rest on the first screen.
enum SplashSlot { logo, tagline }

/// Marks where the first screen shows the same thing as the splash: the splash travels there as it
/// leaves. A logo is a [UniStayLogo] of [LogoSize.lg]; a tagline is a text in [LaunchSplash.taglineStyle].
/// Without a splash above it, it is only its [child].
class SplashAnchor extends StatefulWidget {
  const SplashAnchor({super.key, required this.slot, required this.child});

  final SplashSlot slot;
  final Widget child;

  @override
  State<SplashAnchor> createState() => _SplashAnchorState();
}

class _SplashAnchorState extends State<SplashAnchor> {
  _Landings? _landings;
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final landings = context.dependOnInheritedWidgetOfExactType<_SplashScope>()?.landings;
    if (landings != _landings) {
      _landings?.anchors.remove(this);
      _landings = landings?..anchors.add(this);
    }
    if (landings != null) _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _landings?.anchors.remove(this);
    super.dispose();
  }

  /// Where this is within [ancestor]; null while it is not on the screen in front.
  Rect? rectIn(RenderBox ancestor) {
    if (!mounted || !(_route?.isCurrent ?? true)) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(ancestor), Offset.zero & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final landings = _landings;
    if (landings == null) return widget.child;
    return ValueListenableBuilder<Set<_SplashAnchorState>>(
      valueListenable: landings.claimed,
      // Hidden while the splash is on its way here, so that there are never two.
      builder: (_, claimed, child) => Opacity(opacity: claimed.contains(this) ? 0 : 1, child: child),
      child: widget.child,
    );
  }
}

class _Landings {
  final anchors = <_SplashAnchorState>{};
  final claimed = ValueNotifier<Set<_SplashAnchorState>>(const {});
}

class _SplashScope extends InheritedWidget {
  const _SplashScope({required this.landings, required super.child});

  final _Landings landings;

  @override
  bool updateShouldNotify(_SplashScope old) => old.landings != landings;
}

/// The animated start of an app, over [child] until it is [ready].
///
/// The mark is built from its parts, the name and tagline appear, and the splash then leaves: the logo
/// travels to the [SplashAnchor] of the first screen when there is one, and otherwise the splash fades
/// away. An app that is ready sooner waits for the sequence; one that is ready later keeps a quiet sway
/// going and leaves at once. A tap skips to the end. With reduced motion the finished logo is shown
/// briefly. It plays once, for as long as this widget lives.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({
    super.key,
    required this.brand,
    required this.title,
    required this.tagline,
    required this.ready,
    required this.child,
    this.controller,
  });

  final SplashBrand brand;

  /// The app's name, which is what a screen reader hears.
  final String title;

  final String tagline;

  /// Whether [child] shows the app's first screen rather than still starting.
  final bool ready;

  final Widget child;
  final LaunchSplashController? controller;

  /// The length of the sequence.
  static const sequence = Duration(milliseconds: 1500);

  /// How long the finished logo stays on the screen before the app comes in.
  static const finishedHold = Duration(milliseconds: 1000);

  /// How long the finished logo stays with reduced motion.
  static const reducedHold = Duration(milliseconds: 700);

  /// How long the logo takes to travel to its place on the first screen.
  static const travel = Duration(milliseconds: 640);

  /// How long the splash takes to fade away when there is nowhere to travel to.
  static const fade = Duration(milliseconds: 360);

  /// The same, for an app that was asked to be somewhere else.
  static const hurriedFade = Duration(milliseconds: 160);

  /// The line under the name, here and where it comes to rest.
  static TextStyle taglineStyle(Color color) => TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color);

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

enum _Phase { playing, leaving, done }

class _LaunchSplashState extends State<LaunchSplash> with TickerProviderStateMixin {
  late final AnimationController _build = AnimationController(vsync: this, duration: LaunchSplash.sequence)
    ..addStatusListener(_onBuildStatus);

  /// Seconds since the sequence ended with the app still starting.
  late final AnimationController _idle =
      AnimationController(vsync: this, upperBound: 3600, duration: const Duration(hours: 1));

  late final AnimationController _leave = AnimationController(vsync: this)
    ..addListener(_followLandings)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });

  final _landings = _Landings();
  final _stack = GlobalKey();
  _Phase _phase = _Phase.playing;
  bool _started = false;
  bool _reduced = false;
  bool _held = false;
  bool _leaveScheduled = false;
  Timer? _hold;

  /// The first screen's logo and tagline, once leaving.
  _SplashAnchorState? _logoAnchor;
  _SplashAnchorState? _taglineAnchor;
  Rect? _logoTarget;
  Rect? _taglineTarget;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_maybeLeave);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced = reduceMotionOf(context);
    if (_reduced) _build.value = 1;
    // The clock starts once the first frame is on the screen, so that a slow start loses none of it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _phase != _Phase.playing) return;
      if (_reduced) {
        _hold = Timer(LaunchSplash.reducedHold, _endHold);
      } else if (!_build.isCompleted) {
        _build.forward();
      }
      _maybeLeave();
    });
  }

  @override
  void didUpdateWidget(covariant LaunchSplash old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_maybeLeave);
      widget.controller?.addListener(_maybeLeave);
    }
    if (widget.ready && !old.ready) _maybeLeave();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_maybeLeave);
    _hold?.cancel();
    _build.dispose();
    _idle.dispose();
    _leave.dispose();
    _landings.claimed.dispose();
    super.dispose();
  }

  /// The finished logo has stayed for [LaunchSplash.finishedHold] (or a tap ended it).
  bool _settled = false;

  bool get _sequenceOver => _reduced ? _held : (_build.isCompleted && _settled);

  void _onBuildStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _reduced || _phase != _Phase.playing) return;
    if (!widget.ready) _idle.forward();
    // The logo is done: it stays a moment before the app comes in.
    _hold?.cancel();
    if (_settled) return _maybeLeave();
    _hold = Timer(LaunchSplash.finishedHold, () {
      _settled = true;
      _maybeLeave();
    });
  }

  void _endHold() {
    _held = true;
    _maybeLeave();
  }

  /// A tap: straight to the end of the sequence.
  void _skip() {
    if (_phase != _Phase.playing) return;
    if (_reduced) {
      _hold?.cancel();
      _endHold();
    } else {
      _hold?.cancel();
      _settled = true;
      _build.value = 1;
      _maybeLeave();
    }
  }

  void _maybeLeave() {
    if (_phase != _Phase.playing || _leaveScheduled || !widget.ready) return;
    if (!_sequenceOver && !(widget.controller?.hurried ?? false)) return;
    _leaveScheduled = true;
    // Two frames, in which the router shows the screen it settled on.
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      binding.addPostFrameCallback((_) => _startLeaving());
      binding.scheduleFrame();
    });
    binding.scheduleFrame();
  }

  void _startLeaving() {
    if (!mounted || _phase != _Phase.playing) return;
    _hold?.cancel();
    if (_reduced) return _finish();
    final hurried = widget.controller?.hurried ?? false;
    final ancestor = _stack.currentContext?.findRenderObject();
    if (!hurried && ancestor is RenderBox) {
      final screen = Offset.zero & ancestor.size;
      for (final anchor in _landings.anchors) {
        final rect = anchor.rectIn(ancestor);
        if (rect == null || !rect.overlaps(screen)) continue;
        switch (anchor.widget.slot) {
          case SplashSlot.logo:
            _logoAnchor = anchor;
            _logoTarget = rect;
          case SplashSlot.tagline:
            _taglineAnchor = anchor;
            _taglineTarget = rect;
        }
      }
    }
    // The tagline only travels with the logo.
    if (_logoAnchor == null) _taglineAnchor = null;
    final logo = _logoAnchor;
    final tagline = _taglineAnchor;
    _landings.claimed.value = {if (logo != null) logo, if (tagline != null) tagline};
    _idle.stop();
    setState(() => _phase = _Phase.leaving);
    _leave.duration = _logoAnchor != null
        ? LaunchSplash.travel
        : hurried
            ? LaunchSplash.hurriedFade
            : LaunchSplash.fade;
    _leave.forward();
  }

  /// The first screen may still be arriving, so where the splash is heading is read again each frame.
  void _followLandings() {
    final ancestor = _stack.currentContext?.findRenderObject();
    final logo = _logoAnchor;
    if (logo == null || ancestor is! RenderBox) return;
    final rect = logo.rectIn(ancestor);
    // The screen it was heading for is no longer in front: there is nothing to arrive at.
    if (rect == null) return _finish();
    _logoTarget = rect;
    _taglineTarget = _taglineAnchor?.rectIn(ancestor) ?? _taglineTarget;
  }

  void _finish() {
    if (!mounted || _phase == _Phase.done) return;
    _hold?.cancel();
    _build.stop();
    _idle.stop();
    _leave.stop();
    _landings.claimed.value = const {};
    // A first screen with no app bar would otherwise keep the status bar icons of the splash.
    SystemChrome.setSystemUIOverlayStyle(_statusBarOn(context.palette.background));
    setState(() => _phase = _Phase.done);
  }

  @override
  Widget build(BuildContext context) {
    final done = _phase == _Phase.done;
    return _SplashScope(
      landings: _landings,
      child: Stack(
        key: _stack,
        fit: StackFit.expand,
        textDirection: TextDirection.ltr,
        children: [
          // A screen reader is not told about a screen that cannot be seen yet.
          ExcludeSemantics(excluding: !done, child: widget.child),
          if (!done)
            Positioned.fill(
              child: IgnorePointer(
                // Once it is leaving, the first screen can be used.
                ignoring: _phase == _Phase.leaving,
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: widget.title,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _skip,
                    child: _overlay(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _overlay(BuildContext context) => TweenAnimationBuilder<double>(
        // From the colour of the launch screen to the theme's, which may be known a moment later.
        tween: Tween(begin: 0, end: context.isDark ? 1 : 0),
        duration: motionDuration(context, const Duration(milliseconds: 220)),
        curve: Curves.easeInOut,
        builder: (context, darkness, _) => Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: Listenable.merge([_build, _idle, _leave]),
              builder: (context, _) => _Scene(
                size: box.biggest,
                brand: widget.brand,
                tagline: widget.tagline,
                darkness: darkness,
                progress: _build.value,
                idle: _idle.value,
                leaving: _phase == _Phase.leaving ? _leave.value : 0,
                logoTarget: _logoTarget,
                taglineTarget: _taglineTarget,
              ).build(context),
            ),
          ),
        ),
      );
}

/// One frame of the splash.
class _Scene {
  _Scene({
    required this.size,
    required this.brand,
    required this.tagline,
    required this.darkness,
    required this.progress,
    required this.idle,
    required this.leaving,
    required this.logoTarget,
    required this.taglineTarget,
  });

  final Size size;
  final SplashBrand brand;
  final String tagline;

  /// How far from the light colours to the dark ones.
  final double darkness;

  /// How far through the sequence, and seconds spent waiting after it.
  final double progress;
  final double idle;

  /// How far through leaving.
  final double leaving;
  final Rect? logoTarget;
  final Rect? taglineTarget;

  double get _time => progress * LogoTimeline.total;

  Widget build(BuildContext context) {
    final dark = context.isDark;
    final base = Color.lerp(brand.light, brand.dark, darkness)!;
    final (markSide, nameSize) = UniStayLogo.metricsOf(LogoSize.lg);
    final scaler = MediaQuery.textScalerOf(context);

    Size measure(String text, TextStyle style, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textAlign: TextAlign.center,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth);
      final measured = Size(painter.width, painter.height);
      painter.dispose();
      return measured;
    }

    final nameSizeOnScreen = measure(UniStayLogo.name, UniStayLogo.nameStyle(nameSize, Colors.black), double.infinity);
    final group = Size(
      math.max(markSide, nameSizeOnScreen.width),
      markSide + UniStayLogo.largeGap + nameSizeOnScreen.height,
    );
    final tagWidth = math.min(size.width, 430.0) - 48;
    final tagSize = measure(tagline, LaunchSplash.taglineStyle(Colors.black), math.max(tagWidth / 1.15, 1));
    final room = math.max(size.width - 48, 1.0);
    var grow = [1.45, room / group.width, size.height * 0.46 / group.height].reduce(math.min);
    var tagGrow = 1.15;
    // A short screen with large text makes them all smaller, so that the tagline stays on it.
    final fit = math.min(1.0, (size.height - 32) / (group.height * grow + 16 + tagSize.height * tagGrow));
    grow *= fit;
    tagGrow *= fit;
    final below = 16 + tagSize.height * tagGrow;
    final top = math.max(
      16.0,
      math.min(size.height * 0.45 - group.height * grow / 2, size.height - 16 - below - group.height * grow),
    );
    final logoRest =
        Rect.fromLTWH((size.width - group.width * grow) / 2, top, group.width * grow, group.height * grow);
    // The mark is built in the middle of the screen, a little larger, and moves up to make room.
    final lift = Curves.easeInOutCubic.transform(LogoTimeline.span(_time, 1160, 1720));
    final low = size.height * 0.48 - (logoRest.top + markSide / 2 * grow);
    final logoFrom = logoRest.shift(Offset(0, low * (1 - lift)));

    final taglineFrom = Rect.fromLTWH(
      (size.width - tagSize.width * tagGrow) / 2,
      logoRest.bottom + 16,
      tagSize.width * tagGrow,
      tagSize.height * tagGrow,
    );

    final travelling = logoTarget != null;
    final eased = Curves.easeInOutCubicEmphasized.transform(leaving);
    final logoRect = travelling ? Rect.lerp(logoFrom, logoTarget, eased)! : logoFrom;
    final taglineRect = travelling && taglineTarget != null ? Rect.lerp(taglineFrom, taglineTarget, eased)! : taglineFrom;
    // The mark starts larger than its place beside the name.
    final markGrow = lerpDouble(1.16, 1, lift)!;

    // While the app is still starting, the tassel swings out from the pin and back.
    final sway = -0.2 * (0.5 - 0.5 * math.cos(2 * math.pi * idle / 2.2)) * (1 - LogoTimeline.span(leaving, 0, 0.5));

    final splashPalette = LogoPalette.of(inverted: brand.inverted);
    final splashName = brand.inverted || dark ? Colors.white : AppColors.navy;
    final splashTag = brand.inverted
        ? Colors.white.withValues(alpha: 0.86)
        : Color.lerp(AppColors.slate600, AppColors.slate400, darkness)!;
    final firstName = dark ? Colors.white : AppColors.navy;
    final firstTag = context.palette.primaryText;

    Widget content({
      required LogoPalette palette,
      required Color name,
      required Color tag,
      required double taglineOpacity,
    }) =>
        Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: logoRect,
              child: FittedBox(
                child: SizedBox(
                  width: group.width,
                  height: group.height,
                  child: Column(
                    children: [
                      Transform.scale(
                        scale: markGrow,
                        child: SizedBox.square(
                          dimension: markSide,
                          child: RepaintBoundary(
                            child: CustomPaint(
                              key: const ValueKey('splash-mark'),
                              painter: UniStayLogoPainter(palette: palette, progress: progress, sway: sway),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: UniStayLogo.largeGap),
                      _Name(style: UniStayLogo.nameStyle(nameSize, name), time: _time),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: taglineRect.shift(Offset(
                0,
                14 * (1 - Curves.easeOutCubic.transform(LogoTimeline.span(_time, LogoTimeline.taglineStart, LogoTimeline.taglineEnd))),
              )),
              child: Opacity(
                opacity: (Curves.easeOut.transform(
                            LogoTimeline.span(_time, LogoTimeline.taglineStart, LogoTimeline.taglineEnd)) *
                        taglineOpacity)
                    .clamp(0.0, 1.0),
                child: FittedBox(
                  child: SizedBox(
                    width: tagSize.width,
                    height: tagSize.height,
                    child: Text(tagline, textAlign: TextAlign.center, style: LaunchSplash.taglineStyle(tag)),
                  ),
                ),
              ),
            ),
          ],
        );

    final markCentre = Offset(logoRect.center.dx, logoRect.top + logoRect.height * (markSide / 2) / group.height);
    final markRadius = logoRect.height * (markSide / 2) / group.height * markGrow;

    // The furthest the screen reaches from the mark.
    final reach = Offset(
      math.max(markCentre.dx, size.width - markCentre.dx),
      math.max(markCentre.dy, size.height - markCentre.dy),
    ).distance;

    Widget backdrop(double strength) => ColoredBox(
          // In the dark theme, the launch screen's colour dims into the dark one as the mark arrives.
          color: base,
          child: CustomPaint(
            painter: _GlowPainter(
              centre: markCentre,
              radius: markRadius,
              color: brand.inverted
                  ? (brand == SplashBrand.admin ? AppColors.brightBlue : Colors.white)
                  : AppColors.brightBlue,
              depth: brand.inverted ? 0.2 : lerpDouble(0.15, 0.26, darkness)!,
              time: _time,
              idle: idle,
              strength: strength,
            ),
          ),
        );

    final Widget scene;
    if (travelling && brand.inverted) {
      // The brand colour draws back into the logo, and what it uncovers has the first screen's colours.
      final radius = reach * (1 - const Cubic(0.5, 0.05, 0.7, 0.85).transform(LogoTimeline.span(leaving, 0, 0.68)));
      scene = Stack(
        fit: StackFit.expand,
        children: [
          content(palette: LogoPalette.normal, name: firstName, tag: firstTag, taglineOpacity: 1),
          if (radius > markRadius * 0.6)
            // Once smaller than the mark it thins out, rather than ending as a dot on it.
            Opacity(
              opacity: ((radius - markRadius * 0.6) / markRadius).clamp(0.0, 1.0),
              child: ClipPath(
                clipper: _CircleClipper(Rect.fromCircle(center: markCentre, radius: radius)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    backdrop(1 - leaving),
                    content(palette: splashPalette, name: splashName, tag: splashTag, taglineOpacity: 1),
                  ],
                ),
              ),
            ),
        ],
      );
    } else if (travelling) {
      final shown = 1 - Curves.easeInOut.transform(LogoTimeline.span(leaving, 0.04, 0.7));
      final turn = Curves.easeInOut.transform(LogoTimeline.span(leaving, 0, 0.7));
      scene = Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: shown, child: backdrop(1 - leaving)),
          content(
            palette: LogoPalette.lerp(splashPalette, LogoPalette.normal, turn),
            name: Color.lerp(splashName, firstName, turn)!,
            tag: Color.lerp(splashTag, firstTag, turn)!,
            // Without a tagline to arrive at, it goes with the background.
            taglineOpacity: taglineTarget == null ? shown : 1,
          ),
        ],
      );
    } else {
      // Nowhere to travel to: the splash comes a little closer and dissolves.
      final gone = Curves.easeIn.transform(leaving);
      scene = Opacity(
        opacity: 1 - gone,
        child: Stack(
          fit: StackFit.expand,
          children: [
            backdrop(1),
            Transform.scale(
              scale: 1 + 0.07 * gone,
              child: content(palette: splashPalette, name: splashName, tag: splashTag, taglineOpacity: 1),
            ),
          ],
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBarOn(leaving > 0.5 ? context.palette.background : base),
      child: scene,
    );
  }
}

/// The name, its letters rising into place one after another.
class _Name extends StatelessWidget {
  const _Name({required this.style, required this.time});

  final TextStyle style;
  final double time;

  static const _letters = UniStayLogo.name.length;
  static const _end = LogoTimeline.nameStart + LogoTimeline.nameStagger * (_letters - 1) + LogoTimeline.nameLetter;

  @override
  Widget build(BuildContext context) {
    Widget text() => Text(
          UniStayLogo.name,
          softWrap: false,
          overflow: TextOverflow.visible,
          textDirection: TextDirection.ltr,
          style: style,
        );
    if (time >= _end) return text();
    final painter = TextPainter(
      text: TextSpan(text: UniStayLogo.name, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    // Where each letter ends.
    final edges = [
      0.0,
      for (var i = 1; i < _letters; i++) painter.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx,
      painter.width,
    ];
    final height = painter.height;
    final width = painter.width;
    painter.dispose();
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        textDirection: TextDirection.ltr,
        children: [
          for (var i = 0; i < _letters; i++)
            if (time > LogoTimeline.nameStart + LogoTimeline.nameStagger * i)
              Positioned.fill(
                child: ClipRect(
                  clipper: _LetterClipper(edges[i], edges[i + 1], first: i == 0, last: i == _letters - 1),
                  child: _rising(
                    LogoTimeline.span(
                      time,
                      LogoTimeline.nameStart + LogoTimeline.nameStagger * i,
                      LogoTimeline.nameStart + LogoTimeline.nameStagger * i + LogoTimeline.nameLetter,
                    ),
                    height,
                    text(),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _rising(double u, double height, Widget child) => Transform.translate(
        offset: Offset(0, height * (1 - const Cubic(0.2, 0.9, 0.3, 1.3).transform(u))),
        child: Opacity(opacity: LogoTimeline.span(u, 0, 0.4), child: child),
      );
}

/// One letter's place: it rises into view from the line beneath.
class _LetterClipper extends CustomClipper<Rect> {
  const _LetterClipper(this.left, this.right, {required this.first, required this.last});

  final double left;
  final double right;
  final bool first;
  final bool last;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(first ? left - 4 : left, -size.height * 0.3, last ? right + 4 : right, size.height * 1.04);

  @override
  bool shouldReclip(_LetterClipper old) => old.left != left || old.right != right;
}

class _CircleClipper extends CustomClipper<Path> {
  const _CircleClipper(this.circle);

  final Rect circle;

  @override
  Path getClip(Size size) => Path()..addOval(circle);

  @override
  bool shouldReclip(_CircleClipper old) => old.circle != circle;
}

/// The light behind the mark: it blooms as the halves meet, swells as the cap lands with a ring that
/// spreads from it, and breathes while the app is still starting.
class _GlowPainter extends CustomPainter {
  const _GlowPainter({
    required this.centre,
    required this.radius,
    required this.color,
    required this.depth,
    required this.time,
    required this.idle,
    required this.strength,
  });

  final Offset centre;

  /// Half the side of the mark.
  final double radius;
  final Color color;
  final double depth;
  final double time;
  final double idle;
  final double strength;

  static double _swell(double t, double from, double to) {
    final u = LogoTimeline.span(t, from, to);
    return u <= 0 || u >= 1 ? 0 : math.sin(math.pi * math.pow(u, 0.6));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bloom = Curves.easeOut.transform(LogoTimeline.span(time, 200, 800));
    final meet = _swell(time, LogoTimeline.halvesMeet - 20, LogoTimeline.halvesMeet + 520);
    final land = _swell(time, LogoTimeline.capLand - 20, LogoTimeline.capLand + 560);
    final breath = math.sin(2 * math.pi * idle / 2.2) * (idle / 0.8).clamp(0.0, 1.0);
    final amount = (bloom * 0.7 + meet * 0.6 + land * 0.5 + breath * 0.2) * strength.clamp(0.0, 1.0);
    if (amount > 0) {
      final reach = radius * (2.7 + 0.5 * meet + 0.35 * land + 0.14 * breath);
      final area = Rect.fromCircle(center: centre, radius: reach);
      canvas.drawCircle(
        centre,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: (depth * amount).clamp(0.0, 1.0)),
              color.withValues(alpha: (depth * amount * 0.42).clamp(0.0, 1.0)),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.48, 1],
          ).createShader(area),
      );
    }
    // The ring the cap sends out as it lands.
    final u = LogoTimeline.span(time, LogoTimeline.capLand, LogoTimeline.capLand + 620);
    if (u > 0 && u < 1 && strength > 0) {
      final spread = Curves.easeOutCubic.transform(u);
      canvas.drawCircle(
        centre,
        radius * (0.85 + 1.35 * spread),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6 + 5 * (1 - spread)
          ..color = color.withValues(alpha: (depth * 2.1 * (1 - u) * strength).clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.centre != centre ||
      old.radius != radius ||
      old.color != color ||
      old.depth != depth ||
      old.time != time ||
      old.idle != idle ||
      old.strength != strength;
}
