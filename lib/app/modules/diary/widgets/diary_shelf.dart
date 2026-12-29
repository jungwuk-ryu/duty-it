import 'dart:async';

import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// Pages of the diary side by side on a sheet of squared paper, the last day
/// first.
class DiaryShelf extends StatelessWidget {
  const DiaryShelf({
    super.key,
    required this.role,
    required this.title,
    required this.pages,
    required this.roster,
    required this.now,
    required this.onOpen,
    this.lock,
  });

  final DiaryRole role;

  /// On the tape, such as `12월 근무 일지`.
  final String title;
  final List<DiaryPage> pages;
  final DutyRoster roster;
  final DateTime now;
  final ValueChanged<DiaryDay> onOpen;

  /// What keeps the pages closed. Null while they lie open.
  final DiaryLock? lock;

  static const _margin = 16.0;

  @override
  Widget build(BuildContext context) {
    final isNight = Theme.of(context).brightness == Brightness.dark;
    final inks = PaperInks.on(PlainPaper.grid, isNight: isNight);
    return CustomPaint(
      painter: PaperPainter(PlainPaper.grid, isNight: isNight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _margin),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  label: title,
                  excludeSemantics: true,
                  child: TapeStrip.title(
                    pattern: DiaryTapes.of(role),
                    text: title,
                    height: 34,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(_margin, 9, _margin, 0),
              child: _Sum(
                role,
                pages: pages,
                isLocked: lock != null,
                inks: inks,
              ),
            ),
            if (pages.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(_margin, 4, _margin, 6),
                child: Text(
                  AppUtils.keepWords(switch (role) {
                    DiaryRole.nurse => '근무가 끝나면 한 줄만 남겨도 돼요.',
                    DiaryRole.student => '실습이 끝나면 한 장씩 남겨요.',
                  }),
                  style: TextStyle(
                    color: inks.muted,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              )
            else
              SizedBox(
                height: SmallPage.heightOf(context) + 24,
                child: AnimatedSwitcher(
                  duration: DuoMotion.durationOf(context),
                  child: switch (lock) {
                    final lock? => _Locked(lock, count: pages.length),
                    null => WhileInSight(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(
                          _margin,
                          10,
                          _margin,
                          14,
                        ),
                        itemCount: pages.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, index) => SmallPage(
                          pages[index],
                          key: ValueKey(pages[index].at),
                          roster: roster,
                          now: now,
                          onTap: () => onOpen(pages[index].at),
                        ),
                      ),
                    ),
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// In place of the pages while they are locked. The whole of it opens them.
class _Locked extends StatelessWidget {
  const _Locked(this.lock, {required this.count});

  final DiaryLock lock;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '잠긴 일지 $count장 열기',
    child: Pressable(
      onTap: () => unawaited(lock.open()),
      child: const Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: LockedPages()),
      ),
    ),
  );
}

/// How many days there is something of, and how much was learned.
class _Sum extends StatelessWidget {
  const _Sum(
    this.role, {
    required this.pages,
    required this.isLocked,
    required this.inks,
  });

  final DiaryRole role;
  final List<DiaryPage> pages;
  final bool isLocked;
  final PaperInks inks;

  @override
  Widget build(BuildContext context) {
    final learned = pages
        .where((page) => page.answerTo(DiaryQuestion.learned).trim().isNotEmpty)
        .length;
    TextSpan number(int value) => TextSpan(
      text: '$value',
      style: TextStyle(color: inks.text, fontWeight: FontWeight.w800),
    );
    return Text.rich(
      TextSpan(
        children: pages.isEmpty
            ? const [TextSpan(text: '아직 쓴 날이 없어요')]
            : isLocked
            ? [
                const TextSpan(text: '잠긴 일지 '),
                number(pages.length),
                const TextSpan(text: '장'),
              ]
            : [
                const TextSpan(text: '쓴 날 '),
                number(pages.length),
                const TextSpan(text: '일'),
                if (learned > 0) ...[
                  TextSpan(
                    text: switch (role) {
                      DiaryRole.nurse => ' · 이달의 배움 ',
                      DiaryRole.student => ' · 배운 것 ',
                    },
                  ),
                  number(learned),
                  const TextSpan(text: '개'),
                ],
              ],
      ),
      style: TextStyle(
        color: inks.secondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
    );
  }
}
