import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/diary/widgets/page_look.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/locking_text.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A page of the diary as its owner sees it, and beside it what the server gets
/// of it. That is locked letter by letter, as far as the password goes.
class PagePair extends StatelessWidget {
  const PagePair(
    this.page, {
    super.key,
    required this.count,
    required this.share,
    required this.isLocked,
    required this.isThere,
    required this.roster,
    required this.now,
    this.isCut = false,
  });

  final DiaryPage page;

  /// How many pages there are in all.
  final int count;

  /// How much of the page the password hides.
  final double share;

  /// Whether that is enough to lock it.
  final bool isLocked;

  /// Whether the server has the pages already.
  final bool isThere;
  final DutyRoster roster;
  final DateTime now;

  /// Shows only the upper half, where there is no room for more.
  final bool isCut;

  @override
  Widget build(BuildContext context) {
    final many = count > 1;
    final pages = Row(
      spacing: 5,
      children: [
        Expanded(
          child: _Captioned(
            many ? '내 일지 $count장' : '내가 보는 글',
            child: _Pile(
              isPile: many,
              child: SmallPage(page, roster: roster, now: now),
            ),
          ),
        ),
        Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: context.colors.muted,
        ),
        Expanded(
          child: _Captioned(
            '${isThere ? '서버에 있는' : '서버로 가는'} ${many ? '$count장' : '글'}',
            child: _Pile(
              isPile: many,
              isDark: true,
              child: _ServersPage(page, share: share, isLocked: isLocked),
            ),
          ),
        ),
      ],
    );
    return ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [.7, 1],
          colors: [
            const Color(0xFF000000),
            isCut ? const Color(0x00000000) : const Color(0xFF000000),
          ],
        ).createShader,
        child: ClipRect(
          clipBehavior: isCut ? Clip.hardEdge : Clip.none,
          child: AnimatedAlign(
            alignment: Alignment.topCenter,
            heightFactor: isCut ? .52 : 1,
            duration: DuoMotion.durationOf(context),
            curve: DuoMotion.curve,
            child: pages,
          ),
        ),
      ),
    );
  }
}

class _Captioned extends StatelessWidget {
  const _Captioned(this.caption, {required this.child});

  final String caption;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      child,
      Text(
        AppUtils.keepWords(caption),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: context.colors.secondaryText,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
      ),
    ],
  );
}

/// Has the edges of two more pages look out under one.
class _Pile extends StatelessWidget {
  const _Pile({required this.isPile, required this.child, this.isDark = false});

  final bool isPile;
  final bool isDark;
  final Widget child;

  static const _step = 5.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 2 * _step),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        if (isPile)
          for (final depth in const [2, 1])
            Positioned(
              left: depth * _step,
              right: depth * _step,
              bottom: -depth * _step,
              height: 40,
              child: DecoratedBox(
                decoration: isDark
                    ? _ServersPage.paper
                    : PageLook.of(context).paper,
              ),
            ),
        child,
      ],
    ),
  );
}

/// The server knows neither the day nor a word of what was written.
class _ServersPage extends StatelessWidget {
  const _ServersPage(this.page, {required this.share, required this.isLocked});

  final DiaryPage page;
  final double share;
  final bool isLocked;

  static const paper = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF262A35), Color(0xFF171920)],
    ),
    borderRadius: PageLook.shape,
    border: Border.fromBorderSide(
      BorderSide(color: Color(0x1FFFFFFF), width: .5),
    ),
    boxShadow: [
      BoxShadow(
        color: Color(0x73281E0A),
        blurRadius: 20,
        spreadRadius: -14,
        offset: Offset(0, 12),
      ),
    ],
  );

  /// What anybody could read there.
  static const _bare = Color(0xFFFFC4B8);
  static const _hidden = Color(0xFF93A0C8);

  @override
  Widget build(BuildContext context) {
    TextStyle style(double size, FontWeight weight) => TextStyle(
      color: _bare,
      fontSize: size,
      fontWeight: weight,
      height: 1.5,
    );
    final lock = isLocked ? DecorItem.lock : DecorItem.openLock;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: SmallPage.mostScale,
      child: SizedBox(
        height: SmallPage.heightOf(context),
        child: Stack(
          children: [
            Positioned.fill(
              top: SmallPage.over,
              child: DecoratedBox(
                decoration: paper,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      LockingText(
                        '${page.day.day}일',
                        share: share,
                        style: style(
                          20,
                          FontWeight.w800,
                        ).copyWith(letterSpacing: -.4, height: 1.3),
                        lockedColor: _hidden,
                        maxLines: 1,
                      ),
                      Expanded(
                        child: LockingText(
                          page.gist,
                          share: share,
                          style: style(14, FontWeight.w500),
                          lockedColor: _hidden,
                          maxLines: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              top: 0,
              height: SmallPage.over + 4,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedSwitcher(
                  duration: DuoMotion.durationOf(context),
                  child: ItemPicture(
                    lock,
                    key: ValueKey(lock.id),
                    pose: ItemPose.day,
                    unit: ItemPicture.unitFor(
                      lock.shape(ItemPose.day),
                      width: 28,
                      height: SmallPage.over + 4,
                      most: 18,
                    ),
                    isNight: false,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
