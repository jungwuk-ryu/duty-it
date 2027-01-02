import 'dart:math' as math;

import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Cards in two columns where there is room for two, each in the one that is
/// shorter when its turn comes. Those with nothing to show take no place, and
/// a single one has it all.
///
/// A card keeps its column while it or another one grows. The columns are
/// filled anew when a card comes or goes, and for another [key].
///
/// On a page that is divided by a fold they stand on both sides of that, where
/// each is wide enough: [besideFold].
class CardColumns extends StatelessWidget {
  const CardColumns({
    super.key,
    this.shared = 20,
    this.least = 320,
    this.leftShare = .5,
    required this.children,
  });

  /// How much of the room at their sides the cards of the two columns share.
  /// Each brings its own, as if it stood by itself.
  final double shared;

  /// How wide each column has to be at least, with letters of the usual size.
  final double least;

  /// How much of the width the left one takes.
  final double leftShare;
  final List<Widget> children;

  static double _textScaleOf(BuildContext context) =>
      math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

  /// The columns of a page with a fold in it. Without them everything keeps to
  /// one side of the fold.
  static ({double left, double right})? besideFold(BuildContext context) =>
      switch (DuoLayoutData.of(context).besideFold) {
        final sides?
            when math.min(sides.left, sides.right) >=
                320 * _textScaleOf(context) =>
          sides,
        _ => null,
      };

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: _Columns(
      shared: shared,
      least: least * _textScaleOf(context),
      leftShare: leftShare,
      fold: besideFold(context),
      children: [
        // Read out one card after the other rather than line by line across
        // the two columns.
        for (final (index, card) in children.indexed)
          Semantics(
            key: switch (card.key) {
              final key? => ValueKey(key),
              null => null,
            },
            container: true,
            explicitChildNodes: true,
            sortKey: OrdinalSortKey(index.toDouble()),
            child: card,
          ),
      ],
    ),
  );
}

class _Columns extends MultiChildRenderObjectWidget {
  const _Columns({
    required this.shared,
    required this.least,
    required this.leftShare,
    required this.fold,
    required super.children,
  });

  final double shared;
  final double least;
  final double leftShare;
  final ({double left, double right})? fold;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCardColumns()
    ..shared = shared
    ..least = least
    ..leftShare = leftShare
    ..fold = fold;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderCardColumns)
        ..shared = shared
        ..least = least
        ..leftShare = leftShare
        ..fold = fold;
}

enum _Side { left, right, whole }

class _CardPlace extends ContainerBoxParentData<RenderBox> {
  _Side? side;
}

class _RenderCardColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardPlace>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardPlace> {
  double _shared = 0;
  set shared(double value) {
    if (_shared == value) return;
    _shared = value;
    _startOver();
  }

  double _least = 0;
  set least(double value) {
    if (_least == value) return;
    _least = value;
    _startOver();
  }

  double _leftShare = .5;
  set leftShare(double value) {
    if (_leftShare == value) return;
    _leftShare = value;
    _startOver();
  }

  ({double left, double right})? _fold;
  set fold(({double left, double right})? value) {
    if (_fold == value) return;
    _fold = value;
    _startOver();
  }

  void _startOver() {
    _filledFor = null;
    markNeedsLayout();
  }

  /// The width and the cards the columns were filled for.
  (double, List<RenderBox>)? _filledFor;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardPlace) child.parentData = _CardPlace();
  }

  static bool _isShown(RenderBox child) => child.size.height > 0;

  double _widthOf(_Side side) {
    final width = constraints.maxWidth;
    if (_fold case (:final left, :final right)) {
      return side == _Side.right ? right : left;
    }
    final left = (width + _shared) * _leftShare;
    return switch (side) {
      _Side.left => left,
      _Side.right => width + _shared - left,
      _Side.whole => width,
    };
  }

  void _layOut(RenderBox child, _Side side) {
    (child.parentData! as _CardPlace).side = side;
    child.layout(
      BoxConstraints.tightFor(width: _widthOf(side)),
      parentUsesSize: true,
    );
  }

  /// Whether every card can stay where it is.
  bool _keep(List<RenderBox> children) {
    final filledFor = _filledFor;
    if (filledFor == null || filledFor.$1 != constraints.maxWidth) return false;
    for (final child in children) {
      final side = (child.parentData! as _CardPlace).side;
      if (side == null) return false;
      _layOut(child, side);
    }
    return listEquals(filledFor.$2, children.where(_isShown).toList());
  }

  void _fill(List<RenderBox> children) {
    final hasTwo =
        _fold != null ||
        math.min(_widthOf(_Side.left), _widthOf(_Side.right)) >= _least;
    var left = 0.0;
    var right = 0.0;
    for (final child in children) {
      if (!hasTwo) {
        _layOut(child, _Side.whole);
      } else if (left <= right) {
        _layOut(child, _Side.left);
        left += child.size.height;
      } else {
        _layOut(child, _Side.right);
        right += child.size.height;
      }
    }
    final shown = children.where(_isShown).toList();
    if (shown.length == 1) _layOut(shown.single, _Side.whole);
    _filledFor = (constraints.maxWidth, shown);
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final children = getChildrenAsList();
    if (!_keep(children)) _fill(children);
    var left = 0.0;
    var right = 0.0;
    for (final child in children) {
      final place = child.parentData! as _CardPlace;
      if (place.side == _Side.right) {
        place.offset = Offset(width - child.size.width, right);
        right += child.size.height;
      } else {
        place.offset = Offset(0, left);
        left += child.size.height;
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
