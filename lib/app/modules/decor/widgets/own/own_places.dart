import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/material.dart';

/// The items somebody made, each in its place, and the places that are left.
class OwnPlaces extends StatelessWidget {
  const OwnPlaces({super.key, required this.items, required this.slots});

  final List<OwnItem> items;

  /// How many there is room for.
  final int slots;

  /// More of them nobody takes in at a glance.
  static const _most = 10;
  static const _perRow = 5;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = items.length;
    final places = math.max(slots, count);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
        decoration: BoxDecoration(
          color: colors.subtleSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 11,
          children: [
            Text(
              '내 스티커 $count/$slots칸',
              semanticsLabel: '내 스티커 $slots칸 중 $count칸 썼어요',
              style: TextStyle(
                color: colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
            if (places <= _most)
              ExcludeSemantics(
                child: Column(
                  spacing: 8,
                  children: [
                    for (var from = 0; from < places; from += _perRow)
                      Row(
                        spacing: 8,
                        children: [
                          for (var i = from; i < from + _perRow; i++)
                            Expanded(
                              child: i < places
                                  ? OwnPlace(items.elementAtOrNull(i))
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                  ],
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: math.min(1, count / slots),
                  minHeight: 8,
                  color: colors.accent,
                  backgroundColor: colors.border,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of the places, with what stands there.
class OwnPlace extends StatelessWidget {
  const OwnPlace(this.item, {super.key, this.color});

  /// Null for a free one.
  final OwnItem? item;

  /// Under the item, in place of that of a card.
  final Color? color;

  static const _height = 52.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final item = this.item;
    if (item == null) {
      return SizedBox(
        height: _height,
        child: CustomPaint(
          painter: DashedOutlinePainter(color: colors.border, radius: 14),
        ),
      );
    }
    return Container(
      height: _height,
      decoration: BoxDecoration(
        color: color ?? colors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ItemInCell(item, room: const Size(42, 38), most: 22),
    );
  }
}
