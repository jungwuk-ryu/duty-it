import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_line.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_lock_row.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_shelf.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What a nurse wrote in a month, among the records of it. This month has the
/// page of the last duty at hand as well.
class DiaryMonth extends StatelessWidget {
  const DiaryMonth({super.key, required this.month, required this.now});

  final DateTime month;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final book = DiaryBook.current;
    if (book == null) return const SizedBox.shrink();
    return Obx(() {
      final roster = Get.find<DutyStore>().roster.value;
      // What stands on the pages may be somebody's own.
      DecorBook.current?.decor.value;
      if (book.role != DiaryRole.nurse) return const SizedBox.shrink();
      final pages = book.pagesOf(DiaryRole.nurse, month: month);
      final last = month.year == now.year && month.month == now.month
          ? book.lastDuty(now)
          : null;
      // There is nothing to say about a month without a page, or before the
      // first duty.
      if (pages.isEmpty && last == null) return const SizedBox.shrink();
      final lock = DiaryLock.current;
      final isLocked = lock != null && lock.isLocked;
      void open(DiaryDay at) => unawaited(DiaryPageSheet.show(context, at));
      return RecordSection(
        title: DiaryRole.nurse.title,
        aside: '이 기기에만 저장돼요',
        padding: EdgeInsets.zero,
        children: [
          DiaryShelf(
            role: DiaryRole.nurse,
            title: '${month.month}월 ${DiaryRole.nurse.title}',
            pages: pages,
            roster: roster,
            now: now,
            onOpen: open,
            lock: isLocked ? lock : null,
          ),
          if (last != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: _LastDuty(
                last,
                isWritten:
                    book.find((role: DiaryRole.nurse, day: last.day)) != null,
                next: roster.shiftAfter(now),
                onOpen: open,
              ),
            ),
          if (lock != null && (last != null || isLocked)) ...[
            if (last != null) const DiaryDivider(),
            DiaryLockRow(lock),
          ],
        ],
      );
    });
  }
}

/// The duty that ended last, with its page.
class _LastDuty extends StatelessWidget {
  const _LastDuty(
    this.duty, {
    required this.isWritten,
    required this.next,
    required this.onOpen,
  });

  final DutyShift duty;
  final bool isWritten;
  final DutyShift? next;
  final ValueChanged<DiaryDay> onOpen;

  @override
  Widget build(BuildContext context) {
    final title = '${DutyWords.dateWithWeekday(duty.day)} ${duty.type.name}';
    final action = isWritten ? '펼쳐 보기' : '쓰기';
    return DiaryLine(
      mark: const IconTile(Icons.edit_outlined),
      title: title,
      text: switch (next) {
        _ when !isWritten => '아직 안 썼어요 · 한 줄만 남겨도 돼요',
        DutyShift(:final day, :final type) =>
          '다음 장은 '
              '${day.month == duty.day.month ? '${day.day}일' : DutyWords.date(day)} '
              '${type.name}${KoreanParticle.subject(type.name)} 끝나면',
        null => '마지막 근무까지 썼어요',
      },
      button: RecordButton(
        label: action,
        spoken: '$title 일지 $action',
        onTap: () => onOpen((role: DiaryRole.nurse, day: duty.day)),
      ),
    );
  }
}
