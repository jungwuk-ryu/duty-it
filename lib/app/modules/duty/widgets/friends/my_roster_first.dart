import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Stands in for the time with friends while my own roster has none of the
/// coming days.
class MyRosterFirst extends StatelessWidget {
  const MyRosterFirst({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RecordNote('내 근무표를 넣으면 같이 비는 날을 찾아드려요', top: 6),
      const SizedBox(height: 12),
      MonthFillers(
        isAhead: false,
        onPaint: () {
          // The brush is on the calendar.
          Get.find<MainViewController>().changeTab(
            MainViewController.dutyCalendar,
          );
          Get.find<DutySpaceController>().startPainting();
        },
      ),
    ],
  );
}
