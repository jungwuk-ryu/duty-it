import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Cards in two columns, each in the one that is shorter when its turn comes.
/// Those with nothing to show take no place, and a single one has it all.
class CardColumns extends MultiChildRenderObjectWidget {
  const CardColumns({super.key, this.shared = 20, required super.children});

  /// How much of the room at their sides the cards of the two columns share.
  /// Each brings its own, as if it stood by itself.
  final double shared;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCardColumns(shared);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderCardColumns).shared = shared;
}

class _CardPlace extends ContainerBoxParentData<RenderBox> {}

class _RenderCardColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardPlace>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardPlace> {
  _RenderCardColumns(this._shared);

  double _shared;
  set shared(double value) {
    if (_shared == value) return;
    _shared = value;
    markNeedsLayout();
  }

  /// The only one there was to show. It gets its width at once the next time:
  /// something that moves within it would never come to rest between two.
  RenderBox? _single;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardPlace) child.parentData = _CardPlace();
  }

  static bool _isShown(RenderBox child) => child.size.height > 0;

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final column = (width + _shared) / 2;
    final children = getChildrenAsList();
    void layOut(RenderBox child) => child.layout(
      BoxConstraints.tightFor(width: child == _single ? width : column),
      parentUsesSize: true,
    );
    children.forEach(layOut);
    final shown = children.where(_isShown).toList();
    final single = shown.length == 1 ? shown.single : null;
    if (single != _single) {
      final before = _single;
      _single = single;
      for (final child in children) {
        if (child == before || child == single) layOut(child);
      }
    }
    var left = 0.0;
    var right = 0.0;
    for (final child in children) {
      final place = child.parentData! as _CardPlace;
      final isLeft = left <= right;
      place.offset = Offset(isLeft ? 0 : width - column, isLeft ? left : right);
      if (isLeft) {
        left += child.size.height;
      } else {
        right += child.size.height;
      }
    }
    size = constraints.constrain(Size(width, math.max(left, right)));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
