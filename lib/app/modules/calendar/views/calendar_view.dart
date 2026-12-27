import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_filter_bar.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_view_title_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_invitation.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/calendar_view_controller.dart';

class CalendarView extends GetView<CalendarViewController> {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context) {
    // Unlike the feeds, the calendar stays clear of the status bar.
    return SafeArea(
      left: false,
      right: false,
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: DuitTopAppBar.height,
            child: ColoredBox(
              color: context.colors.canvas,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: HomeAppBar(),
              ),
            ),
          ),
          const DutyInvitation(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      button: true,
                      hint: '다른 달 보기',
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: controller.showDateSelectionBottomModal,
                        // The largest text makes room for the button beside.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Obx(
                            () => CalendarViewTitleSection(
                              dt: controller.currentDate,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Obx(
                  () => _TodayButton(
                    visible: !controller.isTodaySelected,
                    onPressed: () => controller.showToday(
                      animate: !MediaQuery.disableAnimationsOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const CalendarFilterBar(),
          Divider(height: 1, thickness: 1, color: context.colors.border),
          const Expanded(child: _MonthPages()),
        ],
      ),
    );
  }
}

/// The months, one to a page.
class _MonthPages extends StatefulWidget {
  const _MonthPages();

  @override
  State<_MonthPages> createState() => _MonthPagesState();
}

class _MonthPagesState extends State<_MonthPages> {
  final _calendar = Get.find<CalendarViewController>();
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _pages = _calendar.openPages();
  }

  @override
  void dispose() {
    _calendar.closePages(_pages);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _pages,
      onPageChanged: _calendar.onPageChanged,
      itemBuilder: (_, i) {
        final month = _calendar.monthForPage(i);
        return CustomCalendar(key: ValueKey(month), date: month);
      },
    );
  }
}

/// Brings back today, once another day or month is on screen.
class _TodayButton extends StatelessWidget {
  const _TodayButton({required this.visible, required this.onPressed});

  final bool visible;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: DuoMotion.durationOf(context) ~/ 2,
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              shape: const StadiumBorder(),
              backgroundColor: colors.mutedSurface,
              foregroundColor: colors.text,
              minimumSize: const Size(52, 32),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.40,
              ),
            ),
            child: const Text('오늘'),
          ),
        ),
      ),
    );
  }
}
