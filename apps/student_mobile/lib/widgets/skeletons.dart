import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

import 'recommendation_deck.dart';

/// The shape of the home screen while its listings load: the deck of recommendations and a few
/// rows under it.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key, this.shrinkWrap = false});

  /// As tall as its shapes, for standing inside a page that scrolls.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => _Skeleton(
        shrinkWrap: shrinkWrap,
        children: const [
          SkeletonBlock(width: 180, height: 18),
          SizedBox(height: 12),
          DeckSkeleton(),
          SizedBox(height: 24),
          SkeletonBlock(width: 140, height: 18),
          SizedBox(height: 12),
          _RowShape(),
          SizedBox(height: 10),
          _RowShape(),
        ],
      );
}

/// The shape of the search results while the first page loads.
class SearchSkeleton extends StatelessWidget {
  const SearchSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const _Skeleton(
        children: [
          SkeletonBlock(width: 120, height: 12),
          SizedBox(height: 12),
          _LargeCardShape(),
          SizedBox(height: 12),
          _LargeCardShape(),
          SizedBox(height: 12),
          _LargeCardShape(),
        ],
      );
}

/// A grey block standing for content that is on its way.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.width, required this.height, this.radius = 6});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          width: width ?? double.infinity,
          height: height,
          decoration: BoxDecoration(color: context.palette.chip, borderRadius: BorderRadius.circular(radius)),
        ),
      );
}

/// The shape of the recommendation deck: the front card and two peeking out behind it.
class DeckSkeleton extends StatelessWidget {
  const DeckSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final decoration = BoxDecoration(
      color: p.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: p.borderStrong),
    );
    const peek = RecommendationDeck.peek;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: RecommendationDeck.maxWidth),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(top: RecommendationDeck.room, end: RecommendationDeck.room),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final back in const [2, 1])
                PositionedDirectional(
                  top: -peek * back,
                  end: -peek * back,
                  bottom: peek * back * 2,
                  start: peek * back * 2,
                  child: DecoratedBox(decoration: decoration),
                ),
              Container(
                decoration: decoration,
                padding: const EdgeInsets.all(12),
                child: const Column(
                  children: [
                    SkeletonBlock(height: 170, radius: 14),
                    SizedBox(height: 14),
                    SkeletonBlock(width: 200, height: 16),
                    SizedBox(height: 10),
                    SkeletonBlock(width: 120, height: 18),
                    SizedBox(height: 10),
                    SkeletonBlock(width: 160, height: 12),
                    SizedBox(height: 4),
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

class _LargeCardShape extends StatelessWidget {
  const _LargeCardShape();

  @override
  Widget build(BuildContext context) => const SurfaceCard(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            SkeletonBlock(height: 150, radius: 12),
            SizedBox(height: 12),
            SkeletonBlock(width: 200, height: 14),
            SizedBox(height: 8),
            SkeletonBlock(width: 120, height: 12),
          ],
        ),
      );
}

class _RowShape extends StatelessWidget {
  const _RowShape();

  @override
  Widget build(BuildContext context) => const SurfaceCard(
        padding: EdgeInsets.all(10),
        child: Row(
          children: [
            SkeletonBlock(width: 72, height: 72, radius: 12),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                children: [
                  SkeletonBlock(height: 14),
                  SizedBox(height: 8),
                  SkeletonBlock(width: 120, height: 12),
                  SizedBox(height: 8),
                  SkeletonBlock(width: 80, height: 12),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The blocks pulse gently, and hold still with reduced motion. Screen readers hear "Loading".
class _Skeleton extends StatefulWidget {
  const _Skeleton({required this.children, this.shrinkWrap = false});

  final List<Widget> children;
  final bool shrinkWrap;

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final _opacity = Tween<double>(begin: 1, end: 0.45).animate(_controller);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.reset();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: context.l10n.commonLoadingDots,
        child: ExcludeSemantics(
          child: FadeTransition(
            opacity: _opacity,
            child: ListView(
              shrinkWrap: widget.shrinkWrap,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: widget.children,
            ),
          ),
        ),
      );
}
