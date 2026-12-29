import 'dart:math' as math;

import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/widgets.dart';

/// How a sheet stands in the window.
enum SheetShape {
  /// Rises from the bottom edge, as wide as a phone.
  edge,

  /// A card over the middle of a wide window.
  card,

  /// Down the right of a wide window, beside what it is about.
  side,
}

/// Tells what is in a sheet how the sheet stands.
class SheetScope extends InheritedWidget {
  const SheetScope({super.key, required this.shape, required super.child});

  final SheetShape shape;

  static SheetShape of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetScope>()?.shape ??
      SheetShape.edge;

  @override
  bool updateShouldNotify(SheetScope oldWidget) => shape != oldWidget.shape;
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

/// What a page has down its right side. It makes way for a sheet there.
class SheetColumn extends StatelessWidget {
  const SheetColumn({super.key, required this.child});

  /// Of the page, and so of a sheet with the room around it.
  static const width = 402.0;

  /// Whether the window has room for one. A fold divides it already.
  static bool fitsIn(BuildContext context) =>
      AdaptiveLayout.hasColumn(MediaQuery.sizeOf(context)) &&
      DuoLayoutData.of(context).divisions.isEmpty;

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context
        .findAncestorStateOfType<_SheetRoomState>()!
        ._sheets,
    builder: (context, sheets, child) => IgnorePointer(
      ignoring: sheets > 0,
      child: ExcludeSemantics(
        excluding: sheets > 0,
        child: AnimatedOpacity(
          opacity: sheets > 0 ? 0 : 1,
          duration: const Duration(milliseconds: 220),
          child: child,
        ),
      ),
    ),
    child: child,
  );
}
