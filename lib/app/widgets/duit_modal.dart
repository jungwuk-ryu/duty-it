import 'dart:math' as math;
import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';

/// All sheets keep their surface and contents clear of Duo's system rail. In a
/// wide window they do not reach from edge to edge: they are cards over the
/// middle of the page, or take the column beside a calendar.
///
/// One that [floats] is a card on a phone too, just off its bottom edge.
///
/// A sheet that [keepsPageInUse] lets the calendar beside it be touched.
/// Without a column the page waits for it, as for any other.
Future<T?> showDuitBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  ShapeBorder? shape,
  bool useRootNavigator = false,
  bool? showDragHandle,
  Offset? anchorPoint,
  bool keepsPageInUse = false,
  bool floats = false,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final localizations = MaterialLocalizations.of(context);
  final below = _topOf(navigator);
  final isWide = AdaptiveLayout.useNavigationRail(
    MediaQuery.sizeOf(navigator.context),
  );
  final content = GlobalKey(debugLabel: 'sheet');
  return navigator.push(
    _DuitBottomSheetRoute<T>(
      page: below is _DuitBottomSheetRoute ? below.page : below,
      keepsPageInUse: keepsPageInUse,
      floats: floats,
      // Keeps what is in it when the window turns and it stands anew.
      builder: (context) => KeyedSubtree(key: content, child: builder(context)),
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      shape: shape,
      showDragHandle: showDragHandle,
      anchorPoint: anchorPoint,
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      modalBarrierColor: floats
          ? const Color(0x66060810)
          : Theme.of(context).bottomSheetTheme.modalBarrierColor,
      sheetAnimationStyle: isWide || floats
          ? const AnimationStyle(
              duration: Duration(milliseconds: 360),
              reverseDuration: Duration(milliseconds: 240),
            )
          : null,
    ),
  );
}

Route<Object?>? _topOf(NavigatorState navigator) {
  Route<Object?>? top;
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}

class _DuitBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _DuitBottomSheetRoute({
    required this.page,
    required this.keepsPageInUse,
    required this.floats,
    required super.builder,
    required super.capturedThemes,
    super.shape,
    super.showDragHandle,
    super.anchorPoint,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.modalBarrierColor,
    super.sheetAnimationStyle,
  }) : super(isScrollControlled: true, useSafeArea: true);

  /// What it was opened over, under any other sheets.
  final Route<Object?>? page;
  final bool keepsPageInUse;
  final bool floats;

  /// Counts the sheets in the page's column as long as this one is open.
  ValueNotifier<int>? _column;

  @override
  TickerFuture didPush() {
    _column = SheetRoom.sheetsIn(page)?..value += 1;
    return super.didPush();
  }

  @override
  void didComplete(T? result) {
    _column?.value -= 1;
    _column = null;
    super.didComplete(result);
  }

  /// How it stood when it was closed: its page may leave at the same time.
  SheetShape? _lastShape;

  SheetShape _shapeIn(BuildContext context) {
    if (_lastShape case final shape? when !isActive) return shape;
    return _lastShape = !AdaptiveLayout.isWideWindow(context)
        ? (floats ? SheetShape.float : SheetShape.edge)
        : AdaptiveLayout.hasColumn(context) && SheetRoom.sheetsIn(page) != null
        ? SheetShape.side
        : SheetShape.card;
  }

  void _close() {
    if (isCurrent) navigator?.pop();
  }

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (!keepsPageInUse) return barrier;
    return Builder(
      builder: (context) => _shapeIn(context) == SheetShape.side
          // Only what the sheet stands over is out of reach.
          ? Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _close,
                child: const SizedBox(
                  width: SheetColumn.width,
                  height: double.infinity,
                ),
              ),
            )
          : barrier,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final shape = _shapeIn(context);
    if (shape != SheetShape.edge) {
      final sheet = _StandingSheet(
        shape: shape,
        floats: floats,
        left: SheetRoom.leftOf(page),
        controller: controller!,
        showDragHandle: showDragHandle ?? false,
        onClose: _close,
        builder: builder,
      );
      final themed = capturedThemes?.wrap(sheet) ?? sheet;
      return shape == SheetShape.float
          ? DisplayFeatureSubScreen(anchorPoint: anchorPoint, child: themed)
          : themed;
    }
    // Select the pane before Material applies SafeArea. Otherwise its outer
    // SafeArea shrinks constraints while retaining full-screen MediaQuery.size,
    // subtracting a rail on the opposite pane from this sheet's width too.
    return DisplayFeatureSubScreen(
      anchorPoint: anchorPoint,
      child: Builder(
        builder: (paneContext) =>
            super.buildPage(paneContext, animation, secondaryAnimation),
      ),
    );
  }
}

/// A sheet that does not touch the edges of the window.
class _StandingSheet extends StatefulWidget {
  const _StandingSheet({
    required this.shape,
    required this.floats,
    required this.left,
    required this.controller,
    required this.showDragHandle,
    required this.onClose,
    required this.builder,
  });

  final SheetShape shape;
  final bool floats;

  /// What stands at the left of the page.
  final double left;
  final AnimationController controller;
  final bool showDragHandle;
  final VoidCallback onClose;
  final WidgetBuilder builder;

  @override
  State<_StandingSheet> createState() => _StandingSheetState();
}

class _StandingSheetState extends State<_StandingSheet> {
  static const _curve = Cubic(.32, .72, 0, 1);

  /// Keeps the contents from the round corners, as a phone's lower edge does.
  static const _foot = 8.0;

  /// What stays free around a sheet on a phone.
  static const _edge = 8.0;

  late final _eased = CurvedAnimation(
    parent: widget.controller,
    curve: _curve,
    reverseCurve: _curve,
  );

  /// Follows a finger that pulls the card down, and eases otherwise.
  late final _place = ProxyAnimation(_eased);

  @override
  void dispose() {
    _place.parent = kAlwaysDismissedAnimation;
    _eased.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) => _place.parent = widget.controller;

  void _onDragEnd(DragEndDetails _, {required bool isClosing}) {
    final curve = Split(widget.controller.value, endCurve: _curve);
    _place.parent = CurvedAnimation(
      parent: widget.controller,
      curve: curve,
      reverseCurve: curve,
    );
  }

  EdgeInsets _marginIn(MediaQueryData media) {
    final EdgeInsets(:right, :top, :bottom) = media.padding;
    final keyboard = media.viewInsets.bottom;
    if (widget.shape == SheetShape.side) {
      return SheetColumn.marginIn(media.padding);
    }
    if (widget.shape == SheetShape.float) {
      return EdgeInsets.fromLTRB(
        media.padding.left + _edge,
        keyboard > 0 ? top + _edge : math.max(top + _edge, 56),
        right + _edge,
        keyboard + _edge,
      );
    }
    return EdgeInsets.fromLTRB(
      math.max(media.padding.left, widget.left) + 16,
      keyboard > 0 ? top + 10 : math.max(top + 10, 94),
      right + 16,
      keyboard > 0 ? keyboard + 10 : 16 + math.max(0, bottom - 8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final colors = context.colors;
    final isSide = widget.shape == SheetShape.side;
    final margin = _marginIn(media);
    final keyboard = media.viewInsets.bottom;
    final corners = switch (widget.shape) {
      SheetShape.side => SheetColumn.corners,
      SheetShape.float => BorderRadius.circular(42),
      _ => BorderRadius.circular(36),
    };
    // On a phone it goes on under the system's own bar, what is in it does not.
    final foot = widget.shape == SheetShape.float && keyboard == 0
        ? math.max(_foot, media.padding.bottom - _edge)
        : _foot;
    return CustomSingleChildLayout(
      delegate: _StandingSheetLayout(
        place: _place,
        isSide: isSide,
        margin: margin,
      ),
      child: Semantics(
        // Keeps touches on it from the page below.
        hitTestBehavior: SemanticsHitTestBehavior.opaque,
        scopesRoute: true,
        explicitChildNodes: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: wideSheetShadows,
          ),
          child: SheetScope(
            shape: widget.shape,
            floats: widget.floats,
            child: MediaQuery(
              data: media.copyWith(
                padding: EdgeInsets.only(bottom: foot),
                viewPadding: EdgeInsets.only(bottom: foot),
                // A card is above the keyboard, the column goes on behind it.
                size: isSide
                    ? null
                    : Size(media.size.width, media.size.height - keyboard),
                viewInsets: EdgeInsets.only(
                  bottom: isSide ? math.max(0, keyboard - margin.bottom) : 0,
                ),
              ),
              child: BottomSheet(
                animationController: widget.controller,
                enableDrag: !isSide,
                showDragHandle: widget.showDragHandle && !isSide,
                onDragStart: _onDragStart,
                onDragEnd: _onDragEnd,
                onClosing: widget.onClose,
                elevation: 0,
                clipBehavior: Clip.antiAlias,
                // As large as its place: a column to the foot, a card only as
                // high as what it holds.
                constraints: isSide
                    ? const BoxConstraints.expand()
                    : const BoxConstraints(minWidth: double.infinity),
                shape: RoundedRectangleBorder(
                  borderRadius: corners,
                  side: BorderSide(color: colors.border, width: .5),
                ),
                builder: widget.builder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StandingSheetLayout extends SingleChildLayoutDelegate {
  _StandingSheetLayout({
    required this.place,
    required this.isSide,
    required this.margin,
  }) : super(relayout: place);

  static const _cardWidth = 514.0;

  /// From out of the window at 0 to where it stands at 1.
  final Animation<double> place;
  final bool isSide;

  /// What stays free around it.
  final EdgeInsets margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final room = margin.deflateSize(constraints.biggest);
    return isSide
        ? BoxConstraints.tightFor(
            width: SheetColumn.width - 10,
            height: room.height,
          )
        : BoxConstraints(
            minWidth: math.min(_cardWidth, room.width),
            maxWidth: math.min(_cardWidth, room.width),
            maxHeight: room.height,
          );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final t = place.value;
    if (isSide) {
      return Offset(
        size.width - (childSize.width + margin.right) * t,
        margin.top,
      );
    }
    final room = margin.deflateRect(Offset.zero & size);
    return Offset(
      room.center.dx - childSize.width / 2,
      size.height - (childSize.height + margin.bottom) * t,
    );
  }

  @override
  bool shouldRelayout(_StandingSheetLayout oldDelegate) =>
      place != oldDelegate.place ||
      isSide != oldDelegate.isSide ||
      margin != oldDelegate.margin;
}
