import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_types_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/duty/widgets/wish_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_entry.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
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

  @override
  Widget build(BuildContext context) {
    final space = Get.find<DutySpaceController>();
    final assistant = AssistantService.current;
    final page = Navigator.of(context).context;
    final now = space.readNow();
    final roster = Get.find<DutyStore>().roster.value;
    // The first month to come the ward has not announced yet.
    var next = DateTime.utc(now.year, now.month + 1);
    while (DutyMonthSummary.of(roster, next).isStarted) {
      next = DateTime.utc(next.year, next.month + 1);
    }

    /// Closes this sheet, then does [action].
    Widget row(IconData icon, String title, String note, VoidCallback action) =>
        SettingsTile(
          icon: icon,
          title: title,
          subtitle: note,
          onTap: () => Navigator.of(context).pop(action),
        );

    return Obx(() {
      final commute = Get.find<DutyStore>().timing.value.knowsCommute;
      final alarms = wakeEntry();
      final diary = DiaryBook.current;
      final lastDuty = diary?.role == DiaryRole.nurse
          ? diary?.lastDuty(now)
          : null;
      return ConditionSheet(
        title: '무엇을 할까요?',
        children: [
          SettingsCard(
            child: Column(
              children: [
                if (assistant != null && assistant.available.value)
                  row(
                    Icons.auto_awesome_rounded,
                    '듀잇 AI에게 물어보기',
                    '행사, 채용, 간호 업무 무엇이든',
                    () => unawaited(assistant.open(visit: visit)),
                  ),
                row(
                  Icons.document_scanner_outlined,
                  '근무표 사진으로 넣기',
                  '내 줄만 누르면 한 달이 채워져요',
                  () => unawaited(bringInDuties(source: ImportSource.photo)),
                ),
                row(
                  Icons.brush_rounded,
                  '근무표 칠하기',
                  '근무를 고르고 칸을 쓸어서 한 번에',
                  _paint,
                ),
                if (PlanBook.current != null)
                  row(
                    Icons.edit_calendar_outlined,
                    '일정 넣기',
                    '적는 대로 날짜와 시각을 읽어요',
                    () => unawaited(_addPlan(page)),
                  ),
                row(
                  Icons.photo_library_outlined,
                  '쓰던 달력에서 옮겨오기',
                  '캡처 몇 장으로 지난달까지 한 번에',
                  () => unawaited(bringInDuties()),
                ),
                if (lastDuty != null)
                  row(
                    Icons.edit_outlined,
                    '근무 일지 쓰기',
                    '한 줄이면 충분해요',
                    () => unawaited(
                      DiaryPageSheet.show(page, (
                        role: DiaryRole.nurse,
                        day: lastDuty.day,
                      )),
                    ),
                  ),
                row(
                  Icons.favorite_border_rounded,
                  '${next.month}월 희망 오프 고르기',
                  '쉬고 싶은 날을 표시해 둬요',
                  () => unawaited(WishSheet.show(page, next)),
                ),
                row(
                  Icons.sell_outlined,
                  '근무 종류',
                  '병동 근무표의 글자와 시간',
                  () => unawaited(DutyTypesSheet.show(page)),
                ),
                if (alarms != null)
                  row(
                    alarms.icon,
                    alarms.title,
                    alarms.note,
                    () => unawaited(WakeSheet.show(page)),
                  )
                else
                  row(
                    Icons.directions_walk_rounded,
                    '출발 시각 맞추기',
                    commute ? '출퇴근과 준비 시간을 바꿔요' : '언제 일어나고 나설지 알려드려요',
                    () => unawaited(DutyTimingSheet.show(page)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    });
  }
}
