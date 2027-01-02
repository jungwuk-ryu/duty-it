import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Everything there is to put in from the duty space.
class DutyAddSheet extends StatelessWidget {
  const DutyAddSheet({super.key, required this.visit});

  static Future<void> show(
    BuildContext context, {
    required AssistantVisit visit,
  }) async {
    final next = await ConditionSheet.show<void Function()>(
      context,
      (_) => DutyAddSheet(visit: visit),
    );
    next?.call();
  }

  /// Where the assistant opens from.
  final AssistantVisit visit;

  /// For the day the calendar is on, as long as that is not over.
  static Future<void> _addPlan(BuildContext context) async {
    final calendar = Get.find<CalendarViewController>();
    final today = AppUtils.calendarDay(
      Get.find<DutySpaceController>().readNow(),
    );
    final day = calendar.selectedDayIn(calendar.currentDate);
    if (await PlanSheet.add(context, day.isBefore(today) ? today : day)) {
      MainViewController.showTab(MainViewController.dutyCalendar);
    }
  }

  /// On the calendar, wherever this was opened.
  static void _paint() {
    const calendar = MainViewController.dutyCalendar;
    if (Get.find<MainViewController>().pageIndex.value != calendar) {
      MainViewController.showTab(calendar);
    }
    Get.find<DutySpaceController>().startPainting();
  }

  /// What an account is good for among friends is told on their page.
  static void _addFriend(BuildContext context) {
    if (FriendService.current?.isSignedIn.value ?? false) {
      unawaited(AddFriendSheet.show(context));
    } else {
      MainViewController.showTab(MainViewController.dutyFriends);
    }
  }

  /// On the calendar, wherever this was opened.
  static void _decorate(DecorController decor) {
    const calendar = MainViewController.dutyCalendar;
    if (Get.find<MainViewController>().pageIndex.value != calendar) {
      MainViewController.showTab(calendar);
    }
    decor.start();
  }

  @override
  Widget build(BuildContext context) {
    final assistant = AssistantService.current;
    final page = Navigator.of(context).context;
    final now = Get.find<DutySpaceController>().readNow();

    /// Closes this sheet, then does [action].
    Widget way(Widget icon, String title, String note, VoidCallback action) =>
        _Way(
          icon: icon,
          title: title,
          note: note,
          onTap: () => Navigator.of(context).pop(action),
        );

    return Obx(() {
      final diary = DiaryBook.current;
      final written = diary?.role == DiaryRole.nurse
          ? diary?.atHand(DiaryRole.nurse, now: now)
          : null;
      final decor = DecorController.current;
      return ConditionSheet(
        title: '무엇을 할까요?',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (assistant != null && assistant.available.value)
                way(
                  const AssistantFace(size: 32, motion: FaceMotion.still),
                  'AI 콩이에게 물어보기',
                  assistant.canAskAboutDuties
                      ? '나이트가 며칠인지, 수액은 몇 방울인지'
                      : '행사, 채용, 간호 업무 무엇이든',
                  () => unawaited(assistant.open(visit: visit)),
                ),
              way(
                const Icon(Icons.photo_camera_outlined),
                '근무표 넣기',
                '사진, 캡처, 쓰던 달력에서',
                () => unawaited(bringInDuties(source: ImportSource.photo)),
              ),
              way(
                const Icon(Icons.brush_outlined),
                '손가락으로 칠하기',
                '칸을 쓸어서 한 번에',
                _paint,
              ),
              if (PlanBook.current != null)
                way(
                  const Icon(Icons.calendar_today_outlined, size: 20),
                  '일정 넣기',
                  '적는 대로 날짜와 시각을 읽어요',
                  () => unawaited(_addPlan(page)),
                ),
              if (FriendService.current?.isOffered.value ?? false)
                way(
                  const Icon(Icons.people_outline_rounded),
                  '친구 추가',
                  'QR이나 코드로 바로 이어져요',
                  () => _addFriend(page),
                ),
              if (decor != null && decor.isOffered)
                way(
                  const DecorIcon(DecorSign.item, size: 22),
                  '달력 꾸미기',
                  '스티커, 테이프, 손글씨로',
                  () => _decorate(decor),
                ),
              if (written case final at?)
                way(
                  const Icon(Icons.edit_outlined),
                  '근무 일지 쓰기',
                  DiaryWords.title(
                    at,
                    roster: Get.find<DutyStore>().roster.value,
                    now: now,
                  ),
                  () => unawaited(DiaryPageSheet.show(page, at)),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      );
    });
  }
}

/// One of the things to do, as a card of its own.
class _Way extends StatelessWidget {
  const _Way({
    required this.icon,
    required this.title,
    required this.note,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String note;
  final VoidCallback onTap;

  static const _corners = BorderRadius.all(Radius.circular(20));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: colors.mutedSurface,
          borderRadius: _corners,
          child: InkWell(
            borderRadius: _corners,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                spacing: 12,
                children: [
                  // Large text needs its place.
                  if (!stacksForText(context))
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: colors.border.withValues(alpha: .7),
                          width: .5,
                        ),
                      ),
                      child: IconTheme(
                        data: IconThemeData(size: 22, color: colors.icon),
                        child: icon,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppUtils.keepWords(title),
                          semanticsLabel: title,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.32,
                            height: 1.45,
                          ),
                        ),
                        Text(
                          AppUtils.keepWords(note),
                          semanticsLabel: note,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colors.text,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
