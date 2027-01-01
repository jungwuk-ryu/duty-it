import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How a sheet stands in the window.
enum SheetShape {
  /// Rises from the bottom edge, as wide as a phone.
  edge,

  /// A card just off the bottom edge of a phone.
  float,

  /// A card over the middle of a wide window.
  card,

  /// Down the right of a wide window, beside what it is about.
  side,
}

/// Tells what is in a sheet how the sheet stands.
class SheetScope extends InheritedWidget {
  const SheetScope({
    super.key,
    required this.shape,
    this.floats = false,
    required super.child,
  });

  final SheetShape shape;

  /// Whether it stands free of the edges on a phone as well.
  final bool floats;

  static SheetShape of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetScope>()?.shape ??
      SheetShape.edge;

  static bool floatsIn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetScope>()?.floats ?? false;

  @override
  bool updateShouldNotify(SheetScope oldWidget) =>
      shape != oldWidget.shape || floats != oldWidget.floats;
}

/// Tells the sheets over a page where a wide window has room for them.
class SheetRoom extends StatefulWidget {
  const SheetRoom({
    super.key,
    this.left = 0,
    this.hasColumn = false,
    required this.child,
  });

  /// How wide what stands at the left of the page is. A card keeps to the
  /// middle of the rest.
  final double left;

  /// Whether the page has a [SheetColumn] where the window is wide enough for
  /// one. All of its sheets go there then.
  final bool hasColumn;
  final Widget child;

  static final _rooms = <_SheetRoomState>[];

  static Iterable<_SheetRoomState> _of(Route<Object?>? page) =>
      page == null ? const [] : _rooms.where((room) => room._page == page);

  static double leftOf(Route<Object?>? page) =>
      _of(page).fold(0, (left, room) => math.max(left, room.widget.left));

  /// How many sheets the column of [page] holds, or null without a column.
  static ValueNotifier<int>? sheetsIn(Route<Object?>? page) =>
      _of(page).where((room) => room.widget.hasColumn).lastOrNull?._sheets;

  @override
  State<SheetRoom> createState() => _SheetRoomState();
}

class _SheetRoomState extends State<SheetRoom> {
  /// Not disposed: a sheet may be closing while the page has gone.
  final _sheets = ValueNotifier(0);
  Route<Object?>? _page;

  @override
  void initState() {
    super.initState();
    SheetRoom._rooms.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page = ModalRoute.of(context);
  }

  @override
  void dispose() {
    SheetRoom._rooms.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Under what stands free of the edges of a wide window.
const wideSheetShadows = [
  BoxShadow(
    color: Color(0x4D000000),
    blurRadius: 60,
    spreadRadius: -20,
    offset: Offset(0, 24),
  ),
];

/// What a page has down its right side. It makes way for a sheet there.
class SheetColumn extends StatelessWidget {
  const SheetColumn({super.key, this.isCovered = false, required this.child});

  /// Of the page, and so of a sheet with the room around it.
  static const width = 402.0;

  /// Of a sheet there.
  static const corners = BorderRadius.all(Radius.circular(34));

  /// Around a sheet there, in a window with [padding].
  static EdgeInsets marginIn(EdgeInsets padding) => EdgeInsets.fromLTRB(
    0,
    // Over the buttons of the bar on top, all of them.
    math.max(7, padding.top + 3),
    padding.right + 10,
    // The buttons of a system take a side, its line only the middle.
    padding.bottom > 30 ? padding.bottom + 10 : 10,
  );

  /// Whether something else than a sheet stands there.
  final bool isCovered;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context
        .findAncestorStateOfType<_SheetRoomState>()!
        ._sheets,
    builder: (context, sheets, child) =>
        GivesWay(isAway: isCovered || sheets > 0, child: child!),
    child: child,
  );
}

/// Is not there as long as something else has its place.
class GivesWay extends StatelessWidget {
  const GivesWay({super.key, required this.isAway, required this.child});

  final bool isAway;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: isAway,
    child: ExcludeSemantics(
      excluding: isAway,
      child: AnimatedOpacity(
        opacity: isAway ? 0 : 1,
        duration: const Duration(milliseconds: 220),
        child: child,
      ),
    ),
  );
}
