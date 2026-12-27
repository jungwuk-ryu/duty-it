import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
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
          const _Weekdays(),
          for (final week in dutyWeeksOf(month))
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: switch (DutyRoster.dayAfter(week, i)) {
                      final day when day.month == month.month => _WishDay(
                        day: day,
                        wished: wishes.contains(day),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          store.setWishedOff(day, !wishes.contains(day));
                        },
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
              ],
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

class _Weekdays extends StatelessWidget {
  const _Weekdays();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      children: [
        for (final name in const ['일', '월', '화', '수', '목', '금', '토'])
          Expanded(
            child: Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.6,
              ),
            ),
          ),
      ],
    ),
  );
}

class _WishDay extends StatelessWidget {
  const _WishDay({
    required this.day,
    required this.wished,
    required this.onTap,
  });

  final DateTime day;
  final bool wished;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final holiday = KoreanHolidays.nameOf(day);
    final ink = day.weekday == DateTime.sunday || holiday != null
        ? duty.sunday
        : day.weekday == DateTime.saturday
        ? duty.saturday
        : colors.text;
    return Semantics(
      button: true,
      toggled: wished,
      enabled: true,
      label: [DutyWords.dateWithWeekday(day), ?holiday].join(' '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: wished ? colors.accentSurface : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: wished ? colors.accent : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${day.day}',
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.4),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: TextStyle(
                      color: ink,
                      fontSize: 16,
                      fontWeight: wished ? FontWeight.w800 : FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                  if (wished)
                    Icon(
                      Icons.favorite_rounded,
                      size: 10,
                      color: colors.accent,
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
