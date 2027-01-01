import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/diary/widgets/page_look.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Pages nobody can read for now, with a lock on them.
class LockedPages extends StatelessWidget {
  const LockedPages({super.key, this.isOpen = false});

  /// Whether they have just been unlocked: they spread out then.
  final bool isOpen;

  static const _size = Size(276, 190);
  static const _page = Size(128, 134);

  /// How far the pages at the sides lie from the one in the middle, and turned
  /// by how much.
  static const _closed = (aside: Offset(66, 7), tilt: 7 * math.pi / 180);
  static const _open = (aside: Offset(88, 2), tilt: 10 * math.pi / 180);

  /// Nothing anybody wrote.
  static const _left = ['k7', 'k7Q mz2 Xe9', 'p3Vd Hy6 qa', '9sG Lc2 Rw'];
  static const _right = ['b8', 'Zt5 eB8 nK', 'Wj4 c2x mR', 'H7q 7Wj p3'];
  static const _middle = ['p3', 'p3Vd Hy6 qa', 'Zt5 eBn7 Wj', 'k7Q mz2 Xe9'];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder(
      tween: Tween<double>(end: isOpen ? 1 : 0),
      duration: DuoMotion.durationOf(context),
      curve: Curves.easeOutBack,
      builder: (context, share, _) {
        final aside = Offset.lerp(_closed.aside, _open.aside, share)!;
        final tilt = lerpDouble(_closed.tilt, _open.tilt, share)!;
        return SizedBox.fromSize(
          size: _size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              for (final (side, letters) in const [
                (-1, _left),
                (1, _right),
                (0, _middle),
              ])
                Positioned(
                  top: 16 + (side == 0 ? 0 : aside.dy),
                  left: (_size.width - _page.width) / 2 + side * aside.dx,
                  width: _page.width,
                  height: _page.height,
                  child: Transform.rotate(
                    angle: side * tilt,
                    child: _LockedPage(letters),
                  ),
                ),
              Positioned(
                bottom: 1,
                child: ItemPicture(
                  isOpen ? DecorItem.openLock : DecorItem.lock,
                  pose: ItemPose.day,
                  unit: 44,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// What a sheet with something out of the diary shows while that is locked.
class LockedSheet extends StatelessWidget {
  const LockedSheet(this.lock, {super.key, required this.title});

  final DiaryLock lock;
  final String title;

  @override
  Widget build(BuildContext context) => Obx(
    () => ConditionSheet(
      title: title,
      note: '일지가 잠겨 있어요',
      onApply: () => unawaited(lock.open()),
      applyLabel: '${lock.way.value?.by ?? '다시'} 열기',
      children: const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: LockedPages()),
        ),
      ],
    ),
  );
}

/// Pages of other devices among those of this one, which wait for the password.
class SealedPage extends StatelessWidget {
  const SealedPage({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = PageLook.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: SmallPage.mostScale,
      child: SizedBox(
        width: SmallPage.widthOf(context),
        height: SmallPage.heightOf(context),
        child: Semantics(
          button: true,
          label: '잠긴 일지 $count장, 비밀번호 넣기',
          excludeSemantics: true,
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                top: SmallPage.over,
                child: DecoratedBox(
                  decoration: look.paper,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: PageLook.shape,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            Text.rich(
                              TextSpan(
                                text: '$count',
                                style: TextStyle(
                                  color: look.ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.4,
                                  height: 1.3,
                                ),
                                children: [
                                  TextSpan(
                                    text: '장 잠겨 있어요',
                                    style: TextStyle(
                                      color: look.quiet,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                            ),
                            Expanded(
                              child: _LockedLines(LockedPages._middle.skip(1)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned(
                left: 11,
                top: 0,
                height: SmallPage.over + 4,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ItemPicture(
                      DecorItem.lock,
                      pose: ItemPose.day,
                      unit: 17,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
            Expanded(child: _LockedLines(lines)),
          ],
        ),
      ),
    );
  }
}

class _LockedLines extends StatelessWidget {
  const _LockedLines(this.lines);

  final Iterable<String> lines;

  @override
  Widget build(BuildContext context) => Text(
    lines.join('\n'),
    softWrap: false,
    overflow: TextOverflow.clip,
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: PageLook.of(context).quiet,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.5,
    ),
  );
}
