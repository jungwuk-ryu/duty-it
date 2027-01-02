import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/mood_face.dart';
import 'package:duty_it/app/modules/diary/widgets/page_look.dart';
import 'package:duty_it/app/modules/diary/widgets/page_photo.dart';
import 'package:flutter/material.dart';

/// A page as it lies among the others: the day, how it was, and the first
/// thing that was written. A photo lies under that, or all over a page that has
/// nothing else.
class SmallPage extends StatelessWidget {
  const SmallPage(
    this.page, {
    super.key,
    required this.roster,
    required this.now,
    this.onTap,
  });

  final DiaryPage page;
  final DutyRoster roster;
  final DateTime now;

  /// Opens it. One that only shows how it looks is as wide as it is given room.
  final VoidCallback? onTap;

  static const _size = Size(128, 146);

  /// How high the photo is under what was written.
  static const _photo = 54.0;

  /// How far what stands on a page reaches over its edge.
  static const over = 23.0;

  /// The largest its text gets: a row of pages is to stay one.
  static const mostScale = 1.4;

  static double _scaleOf(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, mostScale);

  static double widthOf(BuildContext context) =>
      _size.width * _scaleOf(context);

  /// Together with what stands on it.
  static double heightOf(BuildContext context) =>
      _size.height * _scaleOf(context) + over;

  @override
  Widget build(BuildContext context) {
    final look = PageLook.of(context);
    final title = DiaryWords.title(page.at, roster: roster, now: now);
    final hasWords = page.gist.isNotEmpty;
    final gist = DiaryWords.gist(page);
    final photo = page.photo;
    final isPhoto = photo != null && !hasWords;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: mostScale,
      child: SizedBox(
        width: onTap == null ? null : widthOf(context),
        height: heightOf(context),
        child: Semantics(
          button: onTap != null,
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
                top: over,
                child: DecoratedBox(
                  decoration: look.paper,
                  child: ClipRRect(
                    borderRadius: PageLook.shape,
                    child: Stack(
                      children: [
                        if (photo != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            top: isPhoto ? 0 : null,
                            bottom: 0,
                            height: isPhoto ? null : _photo * _scaleOf(context),
                            child: PagePhoto(photo),
                          ),
                        if (isPhoto) const Positioned.fill(child: _Shade()),
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              onTap: onTap,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  11,
                                  10,
                                  11,
                                  8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [
                                    _Heading(
                                      page,
                                      roster: roster,
                                      ink: isPhoto ? AppColors.white : look.ink,
                                      quiet: isPhoto
                                          ? AppColors.white
                                          : look.quiet,
                                    ),
                                    if (!isPhoto)
                                      Text(
                                        AppUtils.keepWords(gist),
                                        maxLines: photo == null ? 4 : 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: hasWords
                                              ? look.ink
                                              : look.quiet,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          height: 1.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 11,
                top: 0,
                width: 30,
                // Its feet are a little below the edge.
                height: over + 4,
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

/// Over the head of a photo, for the day to be read on it.
class _Shade extends StatelessWidget {
  const _Shade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xA6000000), Color(0x59000000), Color(0x00000000)],
        stops: [0, .28, .58],
      ),
    ),
  );
}

/// The day, its duty and a face.
class _Heading extends StatelessWidget {
  const _Heading(
    this.page, {
    required this.roster,
    required this.ink,
    required this.quiet,
  });

  final DiaryPage page;
  final DutyRoster roster;
  final Color ink;
  final Color quiet;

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
                    color: ink,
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
                    color: quiet,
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
            child: MoodFace(
              mood,
              size: math.min(26, 24 * SmallPage._scaleOf(context)),
            ),
          ),
      ],
    );
  }
}
