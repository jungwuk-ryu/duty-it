import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/diary/widgets/page_look.dart';
import 'package:flutter/material.dart';

/// Pages nobody can read for now, with a lock on them.
class LockedPages extends StatelessWidget {
  const LockedPages({super.key});

  static const _size = Size(276, 190);
  static const _page = Size(128, 134);

  /// How far the pages at the sides lie from the one in the middle.
  static const _aside = Offset(66, 7);
  static const _tilt = 7 * math.pi / 180;

  /// Nothing anybody wrote.
  static const _left = ['k7', 'k7Q mz2 Xe9', 'p3Vd Hy6 qa', '9sG Lc2 Rw'];
  static const _right = ['b8', 'Zt5 eB8 nK', 'Wj4 c2x mR', 'H7q 7Wj p3'];
  static const _middle = ['p3', 'p3Vd Hy6 qa', 'Zt5 eBn7 Wj', 'k7Q mz2 Xe9'];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.fromSize(
      size: _size,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final (side, letters) in const [
            (-1, _left),
            (1, _right),
            (0, _middle),
          ])
            Positioned(
              top: 16 + (side == 0 ? 0 : _aside.dy),
              left: (_size.width - _page.width) / 2 + side * _aside.dx,
              width: _page.width,
              height: _page.height,
              child: Transform.rotate(
                angle: side * _tilt,
                child: _LockedPage(letters),
              ),
            ),
          const Positioned(
            bottom: 1,
            child: ItemPicture(DecorItem.lock, pose: ItemPose.day, unit: 44),
          ),
        ],
      ),
    ),
  );
}

class _LockedPage extends StatelessWidget {
  const _LockedPage(this.letters);

  final List<String> letters;

  @override
  Widget build(BuildContext context) {
    final look = PageLook.of(context);
    final [heading, ...lines] = letters;
    return DecoratedBox(
      decoration: look.paper,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              heading,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: look.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
                height: 1.3,
              ),
            ),
            Expanded(
              child: Text(
                lines.join('\n'),
                softWrap: false,
                overflow: TextOverflow.clip,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: look.quiet,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
