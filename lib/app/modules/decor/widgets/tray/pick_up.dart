import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/modules/decor/models/decor_pick.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lets what a cell of the tray stands for be carried to a day, where a wide
/// window has the calendar beside it. A touch on the day and then on the cell
/// does the same, there as on a phone.
class PickUp extends StatelessWidget {
  const PickUp._(this._pick, {required this._picture, required this.child});

  factory PickUp.item(
    DecorItem item, {
    required ItemPose pose,
    required Size room,
    required Widget child,
  }) {
    final shape = item.shape(pose);
    final unit =
        _larger *
        ItemPicture.unitFor(
          shape,
          width: room.width,
          height: room.height,
          most: ItemInCell.usualMost,
        );
    return PickUp._(
      // By its feet: a finger on its middle would hide it.
      ItemPick(item, Offset(shape.width * unit / 2, shape.height * unit * .78)),
      picture: item is OwnItem && item.picture == null
          ? null
          : ItemPicture(item, pose: pose, unit: unit),
      child: child,
    );
  }

  /// By its start, which lies on the day under the finger.
  factory PickUp.tape(TapePattern pattern, {required Widget child}) => PickUp._(
    TapePick(pattern, const Offset(18, 22)),
    picture: SizedBox(
      width: 116,
      child: TapeStrip(pattern: pattern, height: 26),
    ),
    child: child,
  );

  /// Than in its cell, now that it is in the hand.
  static const _larger = 1.35;

  final DecorPick _pick;

  /// Null while there is none to carry.
  final Widget? _picture;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final picture = _picture;
    if (picture == null || !AdaptiveLayout.isWideWindow(context)) return child;
    return Draggable<DecorPick>(
      data: _pick,
      maxSimultaneousDrags: 1,
      // The other way scrolls the tray.
      affinity: TraySpread.of(context) ? Axis.horizontal : Axis.vertical,
      dragAnchorStrategy: (_, _, _) => _pick.hold,
      onDragStarted: HapticFeedback.selectionClick,
      feedback: ExcludeSemantics(
        child: Material(type: MaterialType.transparency, child: picture),
      ),
      childWhenDragging: Opacity(opacity: .25, child: child),
      child: child,
    );
  }
}
