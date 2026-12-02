import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../tokens/layout_sizes.dart';

/// Gives [child] room of at least [size] by [size] to be touched in, without drawing it any larger:
/// the child sits in the middle, and a touch beside it counts as a touch on it.
class MinTapTarget extends SingleChildRenderObjectWidget {
  const MinTapTarget({super.key, this.size = AppLayout.minTouchTarget, required Widget super.child});

  final double size;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMinTapTarget(size);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMinTapTarget).min = size;
}

class _RenderMinTapTarget extends RenderShiftedBox {
  _RenderMinTapTarget(this._min) : super(null);

  double _min;
  set min(double value) {
    if (value == _min) return;
    _min = value;
    markNeedsLayout();
  }

  double _atLeast(double value) => value < _min ? _min : value;

  @override
  double computeMinIntrinsicWidth(double height) => _atLeast(super.computeMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => _atLeast(super.computeMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) => _atLeast(super.computeMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) => _atLeast(super.computeMaxIntrinsicHeight(width));

  Size _sizeFor(BoxConstraints within, Size inner) =>
      within.constrain(Size(_atLeast(inner.width), _atLeast(inner.height)));

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeFor(constraints, child!.getDryLayout(constraints));

  @override
  void performLayout() {
    final inner = child!..layout(constraints, parentUsesSize: true);
    size = _sizeFor(constraints, inner.size);
    (inner.parentData! as BoxParentData).offset =
        Offset((size.width - inner.size.width) / 2, (size.height - inner.size.height) / 2);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    if (!size.contains(position)) return false;
    final center = child!.size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(center),
      position: center,
      hitTest: (result, _) => child!.hitTest(result, position: center),
    );
  }
}

/// A small control of the app's own: at least 48 px to touch, and one button to screen readers,
/// named by [label] or by the text inside it.
class TapArea extends StatelessWidget {
  const TapArea({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.selected,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  final VoidCallback? onTap;
  final Widget child;

  /// What screen readers call it; needed when [child] has no text.
  final String? label;
  final bool? selected;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        enabled: onTap != null,
        selected: selected,
        label: label,
        child: MinTapTarget(
          // A surface of its own, so that the ink shows over any colour behind it.
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(borderRadius: borderRadius, onTap: onTap, child: child),
          ),
        ),
      );
}
