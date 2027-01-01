import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/month_days.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

/// The days to ask off in a month, one tap each, and the day to do it by.
class WishSheet extends StatelessWidget {
  const WishSheet({super.key, required this.month});

  static Future<void> show(BuildContext context, DateTime month) =>
      ConditionSheet.show(context, (_) => WishSheet(month: month));

  final DateTime month;

  Future<void> _pickDeadline(BuildContext context) async {
    final store = Get.find<DutyStore>();
    final last = DutyRoster.dayAfter(month, DutyRoster.daysIn(month) - 1);
    final first = DateTime.utc(month.year, month.month - 2);
    final today = AppUtils.calendarDay(
      Get.find<DutySpaceController>().readNow(),
    );
    final current = store.wishDeadlines[month] ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) || current.isAfter(last)
          ? first
          : current,
      firstDate: first,
      lastDate: last,
      helpText: '희망 오프 신청 마감일',
      cancelText: '취소',
      confirmText: '선택',
      builder: (context, child) => Localizations.override(
        context: context,
        locale: const Locale('ko', 'KR'),
        delegates: GlobalMaterialLocalizations.delegates,
        child: child!,
      ),
    );
    if (picked != null) {
      store.setWishDeadline(month, AppUtils.calendarDay(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final wishes = store.roster.value.wishes;
      final deadline = store.wishDeadlines[month];
      return ConditionSheet(
        title: '${month.month}월 희망 오프',
        note: '쉬고 싶은 날을 눌러 표시해요. 병동 신청은 따로 해 주세요',
        children: [
          MonthDays(
            month: month,
            dayBuilder: (day) {
              final isWished = wishes.contains(day);
              return MonthDay(
                day: day,
                isChosen: isWished,
                mark: isWished
                    ? Icon(
                        Icons.favorite_rounded,
                        size: 10,
                        color: context.colors.accent,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  store.setWishedOff(day, !isWished);
                },
              );
            },
          ),
          const SizedBox(height: 12),
          SettingsCard(
            child: SettingsTile(
              icon: Icons.event_outlined,
              title: '신청 마감일',
              subtitle: deadline == null
                  ? '정해 두면 며칠 남았는지 보여요'
                  : DutyWords.dateWithWeekday(deadline),
              trailing: deadline == null
                  ? const SettingsChevron()
                  : IconButton(
                      tooltip: '마감일 지우기',
                      onPressed: () => store.setWishDeadline(month, null),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: context.colors.muted,
                      ),
                    ),
              onTap: () => unawaited(_pickDeadline(context)),
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    });
  }
}
