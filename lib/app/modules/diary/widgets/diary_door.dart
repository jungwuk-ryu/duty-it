import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/page_photo.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Under a nurse's calendar: the page of the diary that is at hand. All of
/// them lie among the records.
class DiaryDoor extends StatelessWidget {
  const DiaryDoor({super.key, required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final book = DiaryBook.current;
    if (book == null) return const SizedBox.shrink();
    return Obx(() {
      const role = DiaryRole.nurse;
      if (book.role != role) return const SizedBox.shrink();
      final at = book.atHand(role, now: now);
      final page = book.find(at);
      final isLocked = page != null && (DiaryLock.current?.isLocked ?? false);
      final day = DiaryWords.title(
        at,
        roster: Get.find<DutyStore>().roster.value,
        now: now,
      );
      final action = page == null
          ? '쓰기'
          : isLocked
          ? '열기'
          : '펼쳐 보기';
      return DutyCardFrame(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: WhileInSight(
          child: MarkedLine(
            mark: switch (page?.photo) {
              final photo? when !isLocked => PagePhoto.tile(photo),
              _ => const IconTile(Icons.edit_outlined),
            },
            title: role.title,
            text: page == null || isLocked
                ? day
                : '$day · ${DiaryWords.gist(page)}',
            button: RecordButton(
              label: action,
              spoken: '$day 일지 $action',
              onTap: () => unawaited(DiaryPageSheet.show(context, at)),
            ),
          ),
        ),
      );
    });
  }
}
