import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_divider.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_lock_row.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_shelf.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/page_photo.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_row.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Under a student's calendar: what they wrote about their practice, and the
/// page of the day that is chosen above.
class PracticeDiary extends StatelessWidget {
  const PracticeDiary({super.key, required this.day});

  /// The chosen day. Of days to come there is nothing to write yet, so that
  /// today stands in for them.
  final DateTime Function() day;

  @override
  Widget build(BuildContext context) {
    final book = DiaryBook.current;
    if (book == null) return const SizedBox.shrink();
    return DutyClock(
      builder: (context, now) => Obx(() {
        final roster = Get.find<DutyStore>().roster.value;
        // What stands on the pages may be somebody's own.
        DecorBook.current?.decor.value;
        if (book.role != DiaryRole.student) return const SizedBox.shrink();
        final today = AppUtils.calendarDay(now);
        final chosen = day();
        final at = (
          role: DiaryRole.student,
          day: chosen.isAfter(today) ? today : chosen,
        );
        final pages = book.pagesOf(DiaryRole.student);
        final lock = DiaryLock.current;
        final isLocked = lock != null && lock.isLocked;
        final vault = DiaryVault.current;
        final waiting = vault?.status.value == DiaryVaultStatus.closed
            ? vault!.unseen.value
            : 0;
        void open(DiaryDay at) => unawaited(DiaryPageSheet.show(context, at));
        return DutyCardFrame(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DiaryShelf(
                role: DiaryRole.student,
                title: DiaryWords.shelfOf(pages),
                pages: pages,
                roster: roster,
                now: now,
                onOpen: open,
                lock: isLocked ? lock : null,
                sealed: waiting == 0
                    ? null
                    : (
                        count: waiting,
                        onOpen: () =>
                            unawaited(DiaryVaultSheet.show(context, vault!)),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: WhileInSight(
                  child: _Day(
                    at,
                    page: book.find(at),
                    isToday: at.day == today,
                    isLocked: isLocked,
                    onOpen: () => open(at),
                  ),
                ),
              ),
              if (vault != null && vault.isOffered) ...[
                const DiaryDivider(),
                DiaryVaultRow(vault),
              ],
              // What is locked without a page here is a nurse's.
              if (lock != null && !(isLocked && pages.isEmpty)) ...[
                const DiaryDivider(),
                DiaryLockRow(lock),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.at, {
    required this.page,
    required this.isToday,
    required this.isLocked,
    required this.onOpen,
  });

  final DiaryDay at;
  final DiaryPage? page;
  final bool isToday;
  final bool isLocked;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final page = this.page;
    final date = DutyWords.dateWithWeekday(at.day);
    final action = page == null ? '쓰기' : '펼쳐 보기';
    return MarkedLine(
      mark: switch (page?.photo) {
        final photo? when !isLocked => PagePhoto.tile(photo),
        _ => const IconTile(Icons.edit_outlined),
      },
      title: isToday ? '오늘 일지' : date,
      text: switch (page) {
        null => '학교 양식으로도 출력',
        _ when isLocked => '잠긴 일지',
        final page => DiaryWords.gist(page),
      },
      button: RecordButton(
        label: action,
        spoken: '$date 일지 $action',
        onTap: onOpen,
      ),
    );
  }
}
