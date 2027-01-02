import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/mood_face.dart';
import 'package:duty_it/app/modules/diary/widgets/page_photo.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// On the sheet of a day: its page of the diary, for each day so far.
class DiaryDaySection extends StatelessWidget {
  const DiaryDaySection({super.key, required this.day, required this.now});

  final DateTime day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final book = DiaryBook.current;
    if (book == null) return const SizedBox.shrink();
    return Obx(() {
      final role = book.role;
      if (role == null) return const SizedBox.shrink();
      final at = (role: role, day: day);
      final page = book.find(at);
      if (page == null && !book.isDue(at, now: now)) {
        return const SizedBox.shrink();
      }
      final isLocked = page != null && (DiaryLock.current?.isLocked ?? false);
      final action = isLocked
          ? '열기'
          : page == null
          ? '쓰기'
          : '펼쳐 보기';
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              role.title,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
            WhileInSight(
              child: MarkedLine(
                mark: switch (page) {
                  _ when isLocked => const MoodMark(
                    null,
                    size: 32,
                    icon: Icons.lock_rounded,
                  ),
                  DiaryPage(photo: final photo?, mood: null) => PagePhoto.tile(
                    photo,
                  ),
                  _ => MoodMark(page?.mood, size: 32),
                },
                text: switch (page) {
                  _ when isLocked => '잠긴 일지',
                  final page? => DiaryWords.gist(page),
                  null => '아직 쓴 글 없음',
                },
                button: TrayAction(
                  label: action,
                  spoken: '${DutyWords.date(day)} 일지 $action',
                  onTap: () => unawaited(DiaryPageSheet.show(context, at)),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
