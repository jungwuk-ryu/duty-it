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
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
      sheetAnimationStyle: isWide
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
        ? SheetShape.edge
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
      final sheet = _WideSheet(
        shape: shape,
        left: SheetRoom.leftOf(page),
        controller: controller!,
        showDragHandle: showDragHandle ?? false,
        onClose: _close,
        builder: builder,
      );
      return capturedThemes?.wrap(sheet) ?? sheet;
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
class _WideSheet extends StatefulWidget {
  const _WideSheet({
    required this.shape,
    required this.left,
    required this.controller,
    required this.showDragHandle,
    required this.onClose,
    required this.builder,
  });

  final SheetShape shape;

  /// What stands at the left of the page.
  final double left;
  final AnimationController controller;
  final bool showDragHandle;
  final VoidCallback onClose;
  final WidgetBuilder builder;

  @override
  State<_WideSheet> createState() => _WideSheetState();
}

class _WideSheetState extends State<_WideSheet> {
  static const _curve = Cubic(.32, .72, 0, 1);

  /// Keeps the contents from the round corners, as a phone's lower edge does.
  static const _foot = 8.0;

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
      return EdgeInsets.fromLTRB(
        0,
        // Over the buttons of the bar on top, all of them.
        math.max(7, top + 3),
        right + 10,
        // The buttons of a system take a side, its line only the middle.
        bottom > 30 ? bottom + 10 : 10,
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
    final corners = BorderRadius.circular(isSide ? 34 : 36);
    return CustomSingleChildLayout(
      delegate: _WideSheetLayout(place: _place, isSide: isSide, margin: margin),
      child: Semantics(
        // Keeps touches on it from the page below.
        hitTestBehavior: SemanticsHitTestBehavior.opaque,
        scopesRoute: true,
        explicitChildNodes: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D000000),
                blurRadius: 60,
                spreadRadius: -20,
                offset: Offset(0, 24),
              ),
            ],
          ),
          child: SheetScope(
            shape: widget.shape,
            child: MediaQuery(
              data: media.copyWith(
                padding: const EdgeInsets.only(bottom: _foot),
                viewPadding: const EdgeInsets.only(bottom: _foot),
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

class _WideSheetLayout extends SingleChildLayoutDelegate {
  _WideSheetLayout({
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
  bool shouldRelayout(_WideSheetLayout oldDelegate) =>
      place != oldDelegate.place ||
      isSide != oldDelegate.isSide ||
      margin != oldDelegate.margin;
}
