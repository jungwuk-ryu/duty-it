import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/material.dart';

/// What 듀잇 플러스 is about in one look: the next few days with things of
/// one's own standing on them, and the assistant, which has something to say.
class PlusPicture extends StatelessWidget {
  const PlusPicture({
    super.key,
    required this.says,
    required this.days,
    required this.items,
  });

  static const height = 166.0;
  static const _side = 14.0;

  /// The assistant's words. They have to be true.
  final String says;

  /// From today on, each with the duty it has, where one is known.
  final List<(DateTime, DutyType?)> days;

  /// Stand on the first of the days.
  final List<DecorItem> items;

  @override
  Widget build(BuildContext context) {
    final isNight = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isNight
                ? const [Color(0xFF1C1B33), Color(0xFF3A2540)]
                : const [Color(0xFFFFE9E2), Color(0xFFFBD3CA)],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The light around the assistant.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(.5, -.6),
                  radius: 1.1,
                  colors: isNight
                      ? const [Color(0x3DFFAAA0), Color(0x00FFAAA0)]
                      : const [Color(0xFFFFF9F4), Color(0x00FFF9F4)],
                  stops: const [0, .7],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 40,
              top: 24,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: _Bubble(says, isNight: isNight),
                    ),
                  ),
                  const AssistantFace(size: 66),
                ],
              ),
            ),
            Positioned(
              left: _side,
              right: _side,
              bottom: _side,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  for (final (i, (day, type)) in days.indexed)
                    Expanded(
                      child: _Day(
                        day,
                        type,
                        item: items.elementAtOrNull(i),
                        isNight: isNight,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {required this.isNight});

  final String text;
  final bool isNight;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 196),
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
    decoration: BoxDecoration(
      color: isNight ? const Color(0xFFF6E9E6) : Colors.white,
      borderRadius: const BorderRadius.all(Radius.circular(17))
          .copyWith(bottomRight: const Radius.circular(5)),
    ),
    child: Text(
      AppUtils.keepWords(text),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      // The picture does not grow, so neither does what is in it.
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
      style: const TextStyle(
        color: Color(0xFF2A1512),
        fontSize: 13,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
    ),
  );
}

/// A day as it is on the calendar, with what stands on it.
class _Day extends StatelessWidget {
  const _Day(this.day, this.type, {required this.item, required this.isNight});

  static const _height = 24.0;
  static const _radius = 9.0;

  /// Items stand a little into their day.
  static const _overlap = 4.0;
  static const _most = 60.0;

  final DateTime day;
  final DutyType? type;
  final DecorItem? item;
  final bool isNight;

  @override
  Widget build(BuildContext context) {
    final (type, item) = (this.type, this.item);
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          height: _height,
          child: type == null
              ? _date
              : DutyFill(
                  kind: type.kind,
                  radius: _radius,
                  child: Center(child: DutyLetterText(type, size: 13)),
                ),
        ),
        if (item != null)
          Positioned.fill(
            bottom: _height - _overlap,
            child: LayoutBuilder(
              builder: (context, room) => OverflowBox(
                alignment: Alignment.bottomCenter,
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: ItemPicture(
                  item,
                  pose: ItemPose.day,
                  // Neighbours may touch, but not cover one another.
                  unit: _unitOf(item, math.min(_most, room.maxWidth + 6)),
                  isNight: isNight,
                ),
              ),
            ),
          ),
      ],
    );
  }

  static double _unitOf(DecorItem item, double side) {
    final shape = item.shape(ItemPose.day);
    return side / math.max(shape.width, shape.height);
  }

  Widget get _date => Container(
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: isNight ? .14 : .78),
      borderRadius: BorderRadius.circular(_radius),
    ),
    child: Text(
      '${day.day}',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: isNight ? const Color(0xFFF6E9E6) : const Color(0xFF5B3A35),
        fontSize: 13,
        fontWeight: FontWeight.w800,
        height: 1.2,
      ),
    ),
  );
}
