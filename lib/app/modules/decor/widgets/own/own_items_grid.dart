import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_item_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The items somebody made, laid out to be dragged into another order and to
/// be thrown away. They come out of the row they are chosen from, and keep its
/// places: the way to another one first, the free ones last.
class OwnItemsGrid extends StatefulWidget {
  const OwnItemsGrid(this.decor, {super.key});

  final DecorController decor;

  @override
  State<OwnItemsGrid> createState() => _OwnItemsGridState();
}

class _OwnItemsGridState extends State<OwnItemsGrid> {
  static const _gap = 10.0;

  /// The widest a cell gets, in a wide tray.
  static const _mostWidth = 128.0;

  /// How long a finger rests on an item to take it up, where one that moves
  /// at once scrolls.
  static const _rest = Duration(milliseconds: 180);

  DecorController get _decor => widget.decor;

  MultiDragGestureRecognizer? _recognizer;
  EdgeDraggingAutoScroller? _scroller;

  /// The item in the hand, and the order the others make room for it in.
  String? _held;
  List<String>? _order;

  /// Where the held one is, where the finger has it, and the finger itself on
  /// the screen.
  final _at = ValueNotifier(Offset.zero);
  Offset _grip = Offset.zero;
  Offset _finger = Offset.zero;

  /// Whether the cells have left the row for their own places.
  late bool _isLaidOut = TraySpread.of(context);

  /// Those that are on their way out.
  final _leaving = <OwnItem, Rect>{};

  /// Those that were here before. Any other comes in.
  Set<String>? _known;

  _Places? _laidOut;
  _Places get _places => _laidOut!;

  /// What the grid scrolls in, and which rows of it are built: those in sight
  /// and some beside them.
  ScrollPosition? _page;
  (int first, int last)? _rows;
  static const _margin = 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isLaidOut) setState(() => _isLaidOut = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final page = Scrollable.maybeOf(context)?.position;
    if (page == _page) return;
    _page?.removeListener(_look);
    _page = page?..addListener(_look);
  }

  @override
  void dispose() {
    _page?.removeListener(_look);
    _scroller?.stopAutoScroll();
    _recognizer?.dispose();
    _at.dispose();
    super.dispose();
  }

  /// The rows there are from where the page is scrolled to on.
  (int, int) get _rowsInSight {
    final page = _page;
    final box = context.findRenderObject();
    final above =
        page != null && page.hasPixels && box is RenderBox && box.hasSize
        ? page.pixels -
              RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset
        : 0.0;
    // No tray is as high as the screen.
    final below = above + MediaQuery.sizeOf(context).height;
    return (_places.rowAt(above) - _margin, _places.rowAt(below) + _margin);
  }

  void _look() {
    if (!mounted || _laidOut == null) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _look());
      return;
    }
    final rows = _rowsInSight;
    if (rows != _rows) setState(() => _rows = rows);
  }

  /// In the order they are in, or are about to be.
  List<OwnItem> get _items {
    final own = _decor.decor.own;
    final order = _order;
    return order == null
        ? [...own.values]
        : [
            for (final item in own.values)
              if (!order.contains(item.id)) item,
            for (final id in order) ?own[id],
          ];
  }

  // ---------- Another order ----------

  void _touch(OwnItem item, PointerDownEvent event) {
    if (_held != null) return;
    final page = Scrollable.maybeOf(context)?.position;
    final scrolls = page != null && page.maxScrollExtent > 0;
    _recognizer?.dispose();
    _recognizer =
        (scrolls
              ? DelayedMultiDragGestureRecognizer(
                  delay: _rest,
                  debugOwner: this,
                )
              : ImmediateMultiDragGestureRecognizer(debugOwner: this))
          ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
          ..onStart = ((at) => _take(item, at))
          ..addPointer(event);
  }

  Drag? _take(OwnItem item, Offset finger) {
    final items = _items;
    final index = items.indexWhere((each) => each.id == item.id);
    final box = context.findRenderObject();
    if (_held != null || index < 0 || box is! RenderBox) return null;
    HapticFeedback.mediumImpact();
    final place = _places.ofItem(index).topLeft;
    if (Scrollable.maybeOf(context) case final page?) {
      _scroller = EdgeDraggingAutoScroller(
        page,
        onScrollViewScrolled: () => _carry(_finger),
        velocityScalar: 20,
      );
    }
    setState(() {
      _held = item.id;
      _order = [for (final each in items) each.id];
      _finger = finger;
      _grip = box.globalToLocal(finger) - place;
      _at.value = place;
    });
    return _Hold(onMove: _carry, onEnd: _drop);
  }

  void _carry(Offset finger) {
    final box = context.findRenderObject();
    final held = _held;
    if (held == null || box is! RenderBox || !mounted) return;
    _finger = finger;
    final at = box.globalToLocal(finger) - _grip;
    final order = _order!;
    _at.value = Offset(
      at.dx.clamp(0, math.max(0, _places.width - _places.cell.width)),
      at.dy.clamp(0, math.max(0, _places.height - _places.cell.height)),
    );
    final next = math.min(
      _places.itemAt(_at.value + _places.cell.center(Offset.zero)),
      order.length - 1,
    );
    if (next != order.indexOf(held)) {
      HapticFeedback.selectionClick();
      setState(() {
        order
          ..remove(held)
          ..insert(next, held);
      });
    }
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromCenter(center: finger, width: 56, height: 56),
    );
  }

  void _drop() {
    _scroller?.stopAutoScroll();
    _scroller = null;
    if (!mounted) return;
    final order = _order;
    setState(() {
      _held = null;
      _order = null;
    });
    if (order != null) _decor.orderOwnItems(order);
  }

  /// For those who do not drag.
  void _move(OwnItem item, int by) {
    final order = [for (final each in _items) each.id];
    final index = order.indexOf(item.id);
    order
      ..removeAt(index)
      ..insert(index + by, item.id);
    _decor.orderOwnItems(order);
  }

  // ---------- Away with it ----------

  void _delete(OwnItem item, Rect place) {
    if (!_decor.canOwnItemsReturn) return unawaited(_ask(item));
    if (DuoMotion.durationOf(context) > Duration.zero) {
      setState(() => _leaving[item] = place);
    }
    _decor.deleteOwnItem(item);
  }

  /// Only where no step back brings it back.
  Future<void> _ask(OwnItem item) {
    final days = _decor.book.daysWith(item);
    return showDialog<void>(
      context: context,
      builder: (dialog) => AccountDialog(
        title: '‘${item.name}’${KoreanParticle.object(item.name)} 지울까요?',
        content: days == 0 ? '지우면 되돌릴 수 없어요' : '붙인 $days곳에서도 떼어져요. 되돌릴 수 없어요',
        actionText: '지우기',
        action: () async {
          _decor.deleteOwnItem(item);
          Navigator.of(dialog).pop();
          return true;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = _items;
    final free = FreePlace.countBeside(items.length);
    final motion = DuoMotion.durationOf(context);
    final known = _known;
    _known = {for (final item in items) item.id};
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '내 스티커 정리',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(trayMargin, 6, trayMargin, 0),
        child: LayoutBuilder(
          builder: (context, room) {
            final count = 1 + items.length + free;
            final before = _laidOut;
            final places = _laidOut = _Places(
              width: room.maxWidth,
              // So that a few of them and the way to another make two rows.
              columns: math.max(
                count > 6 ? 4 : 3,
                (room.maxWidth / _mostWidth).ceil(),
              ),
              count: count,
            );
            Widget at(int place, Key key, Widget child, {bool isHeld = false}) {
              final rect = _isLaidOut ? places.of(place) : _Places.inRow(place);
              return ListenableBuilder(
                key: key,
                // The others stay as they are while it is carried about.
                listenable: isHeld ? _at : kAlwaysCompleteAnimation,
                child: child,
                builder: (context, child) => AnimatedPositioned.fromRect(
                  rect: isHeld ? _at.value & places.cell : rect,
                  duration: isHeld || !_isLaidOut ? Duration.zero : motion,
                  curve: Curves.easeOutCubic,
                  child: child!,
                ),
              );
            }

            if (before == null) {
              // It opens at its top.
              final below = MediaQuery.sizeOf(context).height;
              _rows = (0, places.rowAt(below) + _margin);
            } else if (before.cell != places.cell) {
              SchedulerBinding.instance.addPostFrameCallback((_) => _look());
            }
            final (first, last) = _rows!;
            bool isBuilt(int index) {
              final row = (index + 1) ~/ places.columns;
              return row >= first && row <= last;
            }

            Widget cell(int index) {
              final item = items[index];
              final isHeld = item.id == _held;
              return at(
                index + 1,
                ValueKey(item.id),
                isHeld: isHeld,
                _Cell(
                  item,
                  // It grows into its place when it comes back.
                  comesIn:
                      known != null &&
                      !known.contains(item.id) &&
                      motion > Duration.zero,
                  isHeld: isHeld,
                  isOnlyHere: _decor.book.isOnlyHere(item),
                  place: '${items.length}개 중 ${index + 1}번째',
                  onTouch: (event) => _touch(item, event),
                  onDelete: () => _delete(item, places.ofItem(index)),
                  onForward: index == 0 ? null : () => _move(item, -1),
                  onBack: index == items.length - 1
                      ? null
                      : () => _move(item, 1),
                ),
              );
            }

            final held = items.indexWhere((item) => item.id == _held);
            return SizedBox(
              height: places.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  at(
                    0,
                    const ValueKey('make'),
                    MakeItemCell(
                      counts: true,
                      onTap: () => unawaited(makeItemForCalendar()),
                    ),
                  ),
                  for (var i = 0; i < free; i++)
                    at(
                      1 + items.length + i,
                      // Counted from the last, which stays one.
                      ValueKey(('free', free - i)),
                      const FreePlace(),
                    ),
                  for (final MapEntry(key: item, value: place)
                      in _leaving.entries)
                    Positioned.fromRect(
                      key: ValueKey(('leaving', item.id)),
                      rect: place,
                      child: _Leaving(
                        item,
                        onGone: () => setState(() => _leaving.remove(item)),
                      ),
                    ),
                  for (var i = 0; i < items.length; i++)
                    if (i != held && isBuilt(i)) cell(i),
                  // Over all others.
                  if (held >= 0) cell(held),
                ],
              ),
            );
          },
        ),
      ),
    );
  });
}

/// A finger that has an item.
class _Hold extends Drag {
  _Hold({required this.onMove, required this.onEnd});

  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;

  @override
  void update(DragUpdateDetails details) => onMove(details.globalPosition);

  @override
  void end(DragEndDetails details) => onEnd();

  @override
  void cancel() => onEnd();
}

/// Where the cells are. The first is not for an item.
class _Places {
  const _Places({
    required this.width,
    required this.columns,
    required this.count,
  });

  final double width;
  final int columns;
  final int count;

  static const _gap = _OwnItemsGridState._gap;

  double get _side => (width - _gap * (columns - 1)) / columns;

  Size get cell => Size(_side, _side * .92);

  double get height {
    final rows = (count / columns).ceil();
    return rows * (cell.height + _gap) - _gap;
  }

  /// The row at [dy] from the top, which may be none of them.
  int rowAt(double dy) => (dy / (cell.height + _gap)).floor();

  Rect of(int place) =>
      Offset(
        place % columns * (cell.width + _gap),
        place ~/ columns * (cell.height + _gap),
      ) &
      cell;

  Rect ofItem(int index) => of(index + 1);

  /// The index an item gets that is let go at [point].
  int itemAt(Offset point) {
    final column = (point.dx / (cell.width + _gap)).floor();
    final row = (point.dy / (cell.height + _gap)).floor();
    return math.max(0, row * columns + column.clamp(0, columns - 1) - 1);
  }

  /// Where a cell stood before, in the row below the packs.
  static Rect inRow(int place) =>
      Offset(place * 64, 42) & const Size.square(58);
}

class _Cell extends StatelessWidget {
  const _Cell(
    this.item, {
    required this.comesIn,
    required this.isHeld,
    required this.isOnlyHere,
    required this.place,
    required this.onTouch,
    required this.onDelete,
    required this.onForward,
    required this.onBack,
  });

  final OwnItem item;
  final bool comesIn;
  final bool isHeld;
  final bool isOnlyHere;

  /// Which of them it is, for a screen reader.
  final String place;
  final PointerDownEventListener onTouch;
  final VoidCallback onDelete;
  final VoidCallback? onForward;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: [item.name, place, if (isOnlyHere) '이 기기에만 있어요'].join(', '),
      customSemanticsActions: {
        if (onForward case final move?)
          const CustomSemanticsAction(label: '앞으로 옮기기'): move,
        if (onBack case final move?)
          const CustomSemanticsAction(label: '뒤로 옮기기'): move,
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: onTouch,
        child: _Growing(
          begins: comesIn ? .4 : 1,
          child: AnimatedScale(
            scale: isHeld ? 1.07 : 1,
            duration: motion,
            curve: Curves.easeOutCubic,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedContainer(
                  duration: motion,
                  decoration: BoxDecoration(
                    color: isHeld ? colors.surface : colors.mutedSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isHeld ? colors.border : colors.mutedSurface,
                    ),
                    boxShadow: [
                      if (isHeld)
                        const BoxShadow(
                          color: Color(0x33101828),
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                    ],
                  ),
                  child: ExcludeSemantics(child: _Picture(item)),
                ),
                if (isOnlyHere)
                  Positioned(
                    left: 9,
                    top: 9,
                    child: Icon(
                      Icons.cloud_off_rounded,
                      size: 16,
                      color: colors.secondaryText,
                    ),
                  ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: _Remove(
                    label: '${item.name} 지우기',
                    isShown: !isHeld,
                    onTap: onDelete,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.item);

  final OwnItem item;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, cell) => ItemInCell(
      item,
      room: Size(cell.maxWidth * .7, math.max(0, cell.maxHeight * .74)),
      most: ItemInCell.usualMost * cell.maxWidth / 58,
    ),
  );
}

/// In the corner of an item: away with it.
class _Remove extends StatelessWidget {
  const _Remove({
    required this.label,
    required this.isShown,
    required this.onTap,
  });

  final String label;
  final bool isShown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Align(
            alignment: const Alignment(.5, -.5),
            child: AnimatedScale(
              scale: isShown ? 1 : 0,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: isDark ? colors.border : colors.surface,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x2E101828),
                      blurRadius: 5,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(Icons.close_rounded, size: 16, color: colors.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grows to its size as it appears.
class _Growing extends StatelessWidget {
  const _Growing({required this.begins, required this.child});

  final double begins;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    // It ends there whatever it began with, and so never runs again.
    tween: Tween(begin: begins, end: 1.0),
    duration: const Duration(milliseconds: 240),
    curve: Curves.easeOutBack,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: child,
  );
}

/// An item that was thrown away, as it shrinks to nothing.
class _Leaving extends StatelessWidget {
  const _Leaving(this.item, {required this.onGone});

  final OwnItem item;
  final VoidCallback onGone;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: TweenAnimationBuilder(
        tween: Tween(begin: 1.0, end: 0.0),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInCubic,
        onEnd: onGone,
        builder: (context, scale, child) => Opacity(
          opacity: scale,
          child: Transform.scale(scale: scale, child: child),
        ),
        child: _Picture(item),
      ),
    ),
  );
}
