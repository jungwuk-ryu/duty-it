import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/decor_pick.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_landing.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/eager_pan_recognizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The items and tapes of a month, over its days. While the calendar is being
/// decorated they can be touched, and items carried to another day.
///
/// The days themselves tell a screen reader what is on them.
class DecorLayer extends StatefulWidget {
  const DecorLayer({
    super.key,
    required this.grid,
    required this.poseOn,
    required this.tapeTopOn,
  });

  final DecorGrid grid;

  /// How the living items are on a day.
  final ItemPose Function(DateTime day) poseOn;

  /// How far below the top of its week a tape has room: right under what its
  /// days have on them, so that nobody takes it for one of the next week.
  final double Function(TapeAt at) tapeTopOn;

  @override
  State<DecorLayer> createState() => _DecorLayerState();
}

class _DecorLayerState extends State<DecorLayer> {
  final _decor = Get.find<DecorController>();

  /// What stood where when it was last drawn, to tell what was put there just
  /// now.
  Map<DateTime, String>? _stood;
  final _bounces = <(DateTime, String), GlobalKey<ItemBounceState>>{};

  /// The item under the finger, and how far it was moved.
  ({DateTime from, Offset moved, bool isLifted})? _held;

  /// The day under what is carried here from the tray.
  DateTime? _over;

  void _hover(DragTargetDetails<DecorPick> details) {
    final box = context.findRenderObject()! as RenderBox;
    final day = widget.grid.dayAt(
      box.globalToLocal(details.offset + details.data.hold),
    );
    if (day == _over) return;
    setState(() => _over = day);
    if (day != null) HapticFeedback.selectionClick();
  }

  void _drop(DecorPick pick) {
    final day = _over;
    setState(() => _over = null);
    if (day == null) return;
    switch (pick) {
      case ItemPick(:final item):
        _decor.dropItem(item, day);
      case TapePick(:final pattern):
        _decor.dropTape(pattern, day);
    }
  }

  /// So far a finger may slip on a tap.
  static const _slip = 7.0;

  /// The day the lifted item would stand on.
  DateTime? get _target {
    final held = _held;
    if (held == null || !held.isLifted) return null;
    // It stands between two days, so what counts is how far it has come
    // rather than where the finger is.
    final cell = widget.grid.cellOf(held.from);
    return cell == null ? null : widget.grid.dayAt(cell.center + held.moved);
  }

  void _hold(DateTime day) =>
      _held = (from: day, moved: Offset.zero, isLifted: false);

  void _carry(DragUpdateDetails details) {
    final held = _held;
    if (held == null) return;
    final before = _target;
    final moved = held.moved + details.delta;
    final isLifted = held.isLifted || moved.distance > _slip;
    setState(() => _held = (from: held.from, moved: moved, isLifted: isLifted));
    if (isLifted && (!held.isLifted || before != _target)) {
      HapticFeedback.selectionClick();
    }
  }

  void _letGo({bool isCancelled = false}) {
    final held = _held;
    if (held == null) return;
    final target = _target;
    setState(() => _held = null);
    if (isCancelled) return;
    if (!held.isLifted) {
      _decor.choose(held.from);
      _bounces[(held.from, _stood?[held.from])]?.currentState?.squish();
    } else if (target != null) {
      _decor.moveItem(held.from, target);
    }
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Obx(() {
      final Decor(:items, :tapes) = _decor.decor;
      final grid = widget.grid;
      final isOn = _decor.isOn.value;
      final stood = _stood;
      // One that is still on its way stands nowhere yet.
      final coming = StickerLanding.expected.value;
      final standing = {
        for (final MapEntry(key: day, value: id) in items.entries)
          if (grid.contains(day) && id != coming) day: id,
      };
      _stood = standing;
      _bounces.removeWhere((at, _) => standing[at.$1] != at.$2);
      final held = _held;
      final lifted = held != null && held.isLifted ? held.from : null;
      Widget? itemOn(DateTime day) {
        final item = _decor.itemOn(day);
        // Nothing is to be seen before the picture is here.
        if (item == null || item is OwnItem && item.picture == null) {
          return null;
        }
        return _item(
          day,
          item,
          isTouched: isOn && _decor.tool.value == DecorTool.item,
          isNew: stood != null && stood[day] != item.id,
        );
      }

      final frame = isOn ? _frame() : null;
      final ink = context.colors.text;
      final things = Stack(
        clipBehavior: Clip.none,
        children: [
          for (final MapEntry(key: day, value: tape) in tapes.entries)
            if (grid.contains(day)) ?_tape((start: day, tape: tape)),
          // Under the items, which stand close to the edge of their day.
          if (frame != null)
            Positioned.fromRect(
              key: const ValueKey('spot'),
              rect: frame,
              child: IgnorePointer(
                child: SizedBox(key: DecorSight.around(context)?.frameKey),
              ),
            ),
          if (frame != null)
            AnimatedPositioned.fromRect(
              key: const ValueKey('frame'),
              rect: frame,
              duration: DuoMotion.durationOf(context) ~/ 2,
              curve: Curves.easeOutCubic,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _over == null ? null : ink.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(_corner),
                  ),
                  child: CustomPaint(
                    painter: DashedOutlinePainter(
                      color: ink,
                      radius: _corner,
                      width: 2,
                      dash: 5,
                      gap: 4,
                    ),
                  ),
                ),
              ),
            ),
          for (final day in standing.keys.toList()..sort())
            if (day != lifted) ?itemOn(day),
          if (lifted != null) ?itemOn(lifted),
        ],
      );
      return IgnorePointer(
        ignoring: !isOn,
        child: DragTarget<DecorPick>(
          // The days under it are still to be touched.
          hitTestBehavior: HitTestBehavior.translucent,
          onMove: _hover,
          onLeave: (_) => setState(() => _over = null),
          onAcceptWithDetails: (details) => _drop(details.data),
          builder: (_, _, _) => things,
        ),
      );
    }),
  );

  static const _corner = 15.0;

  /// Around what the tool works on.
  Rect? _frame() {
    final grid = widget.grid;
    Rect? around(DateTime? day) {
      final cell = day == null ? null : grid.cellOf(day);
      if (cell == null) return null;
      // Not through the words of a tape.
      final tape = _decor.decor.tapeOver(day!);
      final foot = tape == null ? null : _rectOf(tape)?.top;
      return Rect.fromLTRB(
        cell.left,
        cell.top,
        cell.right,
        math.min(cell.bottom, foot ?? cell.bottom),
      ).deflate(1);
    }

    if (_over case final day?) return around(day);
    if (_held?.isLifted ?? false) return around(_target);
    switch (_decor.tool.value) {
      case DecorTool.item:
        return around(_decor.day);
      case DecorTool.tape:
      case DecorTool.text:
        if (_decor.tool.value == DecorTool.text && _decor.writesTitle.value) {
          return null;
        }
        final tape = _decor.tape;
        if (tape == null) return around(_decor.day);
        return _rectOf(tape)?.inflate(3.5);
      case DecorTool.dDay:
        return around(_decor.dDay?.date);
      case DecorTool.paper:
        return null;
    }
  }

  Rect? _rectOf(TapeAt at) =>
      widget.grid.tapeRect(at, below: widget.tapeTopOn(at));

  Widget? _tape(TapeAt at) {
    final rect = _rectOf(at);
    final pattern = at.tape.pattern;
    if (rect == null || pattern == null) return null;
    return Positioned.fromRect(
      key: ValueKey(('tape', at.start)),
      // It is thin: what is around it belongs to nobody.
      rect: Rect.fromLTRB(rect.left, rect.top - 3, rect.right, rect.bottom + 5),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _decor.chooseTape(at.start),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 3, 0, 5),
          child: TapeStrip(
            pattern: pattern,
            text: at.tape.text,
            height: rect.height,
            fontSize: 12 * widget.grid.scale,
          ),
        ),
      ),
    );
  }

  /// More of the page than the picture answers to a finger.
  static const _around = EdgeInsets.fromLTRB(8, 6, 6, 10);

  Widget? _item(
    DateTime day,
    DecorItem item, {
    required bool isTouched,
    required bool isNew,
  }) {
    final pose = widget.poseOn(day);
    final shape = item.shape(pose);
    final seat = widget.grid.itemOn(day, shape);
    if (seat == null) return null;
    final held = _held;
    final isLifted = held != null && held.isLifted && held.from == day;
    final picture = ItemBounce(
      key: _bounces[(day, item.id)] ??= GlobalKey(),
      shape: shape,
      lands: isNew,
      child: ItemPicture(item, pose: pose, unit: seat.unit),
    );
    final foot = Alignment(shape.footX * 2 - 1, 1);
    return Positioned.fromRect(
      key: ValueKey(('item', day, item.id)),
      rect: _around.inflateRect(
        isLifted ? seat.rect.shift(held.moved) : seat.rect,
      ),
      child: IgnorePointer(
        ignoring: !isTouched,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          gestures: {
            EagerPanRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerPanRecognizer>(
                  EagerPanRecognizer.new,
                  (recognizer) => recognizer
                    ..onDown = ((_) => _hold(day))
                    ..onUpdate = _carry
                    ..onEnd = ((_) => _letGo())
                    ..onCancel = () => _letGo(isCancelled: true),
                ),
          },
          child: Padding(
            padding: _around,
            child: AnimatedContainer(
              duration: DuoMotion.durationOf(context) ~/ 2,
              curve: Curves.easeOutCubic,
              transformAlignment: foot,
              transform: isLifted
                  ? (Matrix4.translationValues(0, -7, 0)
                      ..scaleByDouble(1.25, 1.25, 1, 1))
                  : Matrix4.identity(),
              child: picture,
            ),
          ),
        ),
      ),
    );
  }
}
