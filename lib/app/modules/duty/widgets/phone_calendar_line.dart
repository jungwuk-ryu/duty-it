import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_line.dart';
import 'package:duty_it/app/modules/settings/widgets/calendar_apps_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Offers to show what is in the phone's calendar, which most expect to see
/// here by itself. It is there until the system lets us look, and goes for good
/// once it was answered or sent away.
class PhoneCalendarLine extends StatelessWidget {
  const PhoneCalendarLine({super.key, this.below = 0});

  /// More room to what follows it, while it is there.
  final double below;

  static bool get isDue =>
      Get.isRegistered<DutySpaceController>() &&
      Get.find<DutySpaceController>().deviceCalendar.isMissing &&
      !Get.find<DutyStore>().hidesPhoneOffer.value;

  static Future<void> _join() async {
    final calendar = Get.find<DutySpaceController>().deviceCalendar;
    if (!await calendar.toggle()) return;
    if (calendar.isMissing) {
      // A no is not asked about again.
      Get.find<DutyStore>().hidePhoneOffer();
    } else {
      AppUtils.showSnackBar(
        '폰 캘린더를 이었어요',
        mainButton: SnackAction(
          label: '다른 캘린더 잇기',
          onTap: () => unawaited(CalendarAppsSheet.show(Get.context!)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Obx(
    () => isDue
        ? Padding(
            padding: EdgeInsets.only(bottom: below),
            child: CalendarLine(
              sign: Icon(
                Icons.calendar_month_rounded,
                size: 26,
                color: context.colors.accent,
              ),
              question: '내 일정이 안 보이나요?',
              answer: '폰 캘린더 잇기',
              onTap: _join,
              closing: '다시 보지 않기',
              onClose: Get.find<DutyStore>().hidePhoneOffer,
            ),
          )
        : const SizedBox(width: double.infinity),
  );
}
