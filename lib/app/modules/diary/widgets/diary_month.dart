import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_divider.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_lock_row.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_shelf.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_row.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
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
      final isNow = month.year == now.year && month.month == now.month;
      final last = isNow ? book.lastDuty(now) : null;
      final vault = DiaryVault.current;
      final status = vault?.status.value;
      // Nobody can tell yet which months those are of. They wait with the
      // pages of this one.
      final waiting = isNow && status == DiaryVaultStatus.closed
          ? vault!.unseen.value
          : 0;
      // There is nothing to say about a month without a page, or before the
      // first duty.
      if (pages.isEmpty && last == null && waiting == 0) {
        return const SizedBox.shrink();
      }
      final lock = DiaryLock.current;
      final isLocked = lock != null && lock.isLocked;
      void open(DiaryDay at) => unawaited(DiaryPageSheet.show(context, at));
      final rows = [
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
        if (isNow && vault != null && vault.isOffered) DiaryVaultRow(vault),
        if (lock != null && (last != null || isLocked)) DiaryLockRow(lock),
      ];
      return RecordSection(
        title: DiaryRole.nurse.title,
        aside: VaultWords.where(status, apart: vault?.apart.value ?? 0),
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
            sealed: waiting == 0
                ? null
                : (
                    count: waiting,
                    onOpen: () =>
                        unawaited(DiaryVaultSheet.show(context, vault!)),
                  ),
          ),
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const DiaryDivider(),
            row,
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
    return MarkedLine(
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
