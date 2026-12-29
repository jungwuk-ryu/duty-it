import 'dart:math' as math;

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/mood_face.dart';
import 'package:flutter/material.dart';

/// A page as it lies among the others: the day, how it was, and the first
/// thing that was written.
class SmallPage extends StatelessWidget {
  const SmallPage(
    this.page, {
    super.key,
    required this.roster,
    required this.now,
    required this.onTap,
  });

  final DiaryPage page;
  final DutyRoster roster;
  final DateTime now;
  final VoidCallback onTap;

  static const _size = Size(128, 146);

  /// How far what stands on a page reaches over its edge.
  static const _over = 23.0;

  /// The largest its text gets: a row of pages is to stay one.
  static const _mostScale = 1.4;

  static double _scaleOf(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, _mostScale);

  static double widthOf(BuildContext context) =>
      _size.width * _scaleOf(context);

  /// Together with what stands on it.
  static double heightOf(BuildContext context) =>
      _size.height * _scaleOf(context) + _over;

  @override
  Widget build(BuildContext context) {
    final look = _PageLook.of(context);
    final title = DiaryWords.title(page.at, roster: roster, now: now);
    final hasWords = page.gist.isNotEmpty;
    final gist = DiaryWords.gist(page);
    const shape = BorderRadius.all(Radius.circular(16));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _mostScale,
      child: SizedBox(
        width: widthOf(context),
        height: heightOf(context),
        child: Semantics(
          button: true,
          label: [
            title,
            if (page.mood case final mood?) '기분 ${mood.label}',
            gist,
          ].join(', '),
          excludeSemantics: true,
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                top: _over,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [look.top, look.foot],
                    ),
                    borderRadius: shape,
                    border: Border.all(color: look.rim, width: .5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x73281E0A),
                        blurRadius: 20,
                        spreadRadius: -14,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: shape,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            _Heading(page, roster: roster, look: look),
                            Expanded(
                              child: Text(
                                AppUtils.keepWords(gist),
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: hasWords ? look.ink : look.quiet,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 11,
                top: 0,
                width: 30,
                // Its feet are a little below the edge.
                height: _over + 4,
                child: IgnorePointer(
                  child: DiaryItem(
                    page,
                    roster: roster,
                    room: const Size(28, 27),
                    most: 15,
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

/// The day, its duty and a face.
class _Heading extends StatelessWidget {
  const _Heading(this.page, {required this.roster, required this.look});

  final DiaryPage page;
  final DutyRoster roster;
  final _PageLook look;

  @override
  Widget build(BuildContext context) {
    final day = page.day;
    final weekday = AppUtils.weekDay2Text(day.weekday);
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 5,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    color: look.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.4,
                    height: 1.3,
                  ),
                ),
                Text(
                  switch (page.role) {
                    DiaryRole.nurse => [
                      weekday,
                      ?DiaryWords.dutyOn(page.at, roster: roster),
                    ].join(' · '),
                    // Pages of several months lie side by side.
                    DiaryRole.student => '${day.month}월 $weekday',
                  },
                  style: TextStyle(
                    color: look.quiet,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (page.mood case final mood?)
          Transform.translate(
            offset: const Offset(3, -1),
            child: MoodFace(mood, size: math.min(26, 24 * look.scale)),
          ),
      ],
    );
  }
}

class _PageLook {
  _PageLook.of(BuildContext context)
    : scale = SmallPage._scaleOf(context),
      _isNight = Theme.of(context).brightness == Brightness.dark;

  final double scale;
  final bool _isNight;

  Color get top => Color(_isNight ? 0xFF322E27 : 0xFFFFFFFF);
  Color get foot => Color(_isNight ? 0xFF28251F : 0xFFFFF9EC);
  Color get rim => Color(_isNight ? 0x1FFFFFFF : 0x293C321E);
  Color get ink => Color(_isNight ? 0xFFF2EDE3 : 0xFF2B2620);
  Color get quiet => Color(_isNight ? 0xFFC9C1B2 : 0xFF5E574C);
}
