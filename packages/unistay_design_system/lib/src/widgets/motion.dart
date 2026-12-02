import 'package:flutter/material.dart';

/// Whether the system asks for no animation.
bool reduceMotionOf(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [duration], or none when the system asks for no animation.
Duration motionDuration(BuildContext context, Duration duration) =>
    reduceMotionOf(context) ? Duration.zero : duration;

/// A new page fades in as it rises a little. With reduced motion it is simply there. With [base]
/// the platform's own transition is used instead (and switched off the same way).
class UniPageTransitionsBuilder extends PageTransitionsBuilder {
  const UniPageTransitionsBuilder({this.base});

  final PageTransitionsBuilder? base;

  @override
  Duration get transitionDuration => base?.transitionDuration ?? const Duration(milliseconds: 250);

  @override
  Duration get reverseTransitionDuration => base?.reverseTransitionDuration ?? const Duration(milliseconds: 200);

  @override
  DelegatedTransitionBuilder? get delegatedTransition => base?.delegatedTransition;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    if (reduceMotionOf(context)) return child;
    final base = this.base;
    if (base != null) return base.buildTransitions(route, context, animation, secondaryAnimation, child);
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(Tween(begin: const Offset(0, 0.04), end: Offset.zero)),
        child: child,
      ),
    );
  }
}

/// A total that counts up to [value] when it first shows, and on to a new value when it changes.
/// With reduced motion it shows the value at once. Screen readers hear only the value itself.
class CountUpText extends StatelessWidget {
  const CountUpText({super.key, required this.value, required this.format, this.style});

  final int value;

  /// How a number is written, for example with thousands separators.
  final String Function(int value) format;
  final TextStyle? style;

  static const duration = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) => Semantics(
        label: format(value),
        child: ExcludeSemantics(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: motionDuration(context, duration),
            curve: Curves.easeOutCubic,
            // A number is written left to right in either language.
            builder: (_, v, __) => Text(format(v.round()), textDirection: TextDirection.ltr, style: style),
          ),
        ),
      );
}
