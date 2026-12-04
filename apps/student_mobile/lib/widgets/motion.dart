import 'package:flutter/material.dart';

bool _reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// The places a listing's photo can be opened from. One listing can show in several of them at once
/// (the tabs stay mounted), so each has its own tag.
enum PhotoPlace { recommended, recent, featured, nearest, search, saved, viewed }

/// The tag shared by the photo of [listingId] in [place] and the first photo of its details page.
String listingPhotoTag(PhotoPlace place, String listingId) => 'listing-photo:${place.name}:$listingId';

/// A listing's photo that moves between a card and the details page. Without a [tag], on a hidden
/// tab, or with reduced motion, it stays where it is.
class ListingHero extends StatelessWidget {
  const ListingHero({super.key, required this.tag, required this.child});

  /// Marks the photo while it is on its way.
  static const flightKey = ValueKey('listing-photo-flight');

  final String? tag;
  final Widget child;

  /// The card's photo is the one already loaded, so it is what flies, in both directions.
  static Widget _cardPhoto(BuildContext flight, Animation<double> animation, HeroFlightDirection direction,
      BuildContext from, BuildContext to) {
    final card = direction == HeroFlightDirection.push ? from : to;
    return KeyedSubtree(key: flightKey, child: (card.widget as Hero).child);
  }

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null) return child;
    return HeroMode(
      // A hidden tab's tickers are off: nothing may fly to or from it.
      enabled: !_reduceMotion(context) && TickerMode.valuesOf(context).enabled,
      child: Hero(tag: tag, flightShuttleBuilder: _cardPhoto, child: child),
    );
  }
}

/// Gives its heart a short "pop" when [saved] turns true.
class HeartPop extends StatefulWidget {
  const HeartPop({super.key, required this.saved, required this.child});

  final bool saved;
  final Widget child;

  @override
  State<HeartPop> createState() => _HeartPopState();
}

class _HeartPopState extends State<HeartPop> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35).chain(CurveTween(curve: Curves.easeOut)), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 1),
  ]).animate(_controller);

  @override
  void didUpdateWidget(covariant HeartPop old) {
    super.didUpdateWidget(old);
    if (widget.saved == old.saved) return;
    if (widget.saved && !_reduceMotion(context)) {
      _controller.forward(from: 0);
    } else {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.child);
}
