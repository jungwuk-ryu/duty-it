import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_foot.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_bar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_months.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The roster by the month: the month's name with the ways to another, its
/// weeks, and what their marks mean.
class DutyCalendar extends StatelessWidget {
  const DutyCalendar({super.key, required this.today, required this.onDay});

  final DateTime today;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final space = Get.find<DutySpaceController>();
    return CalendarPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Inset(
            child: DutyMonthBar(
              today: today,
              trailing: Obx(() {
                // One thing at a time.
                if (DecorController.current?.isOn.value ?? false) {
                  return const SizedBox(width: 2);
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Where the bar is full the layers lead there as well.
                    if (!space.isPainting.value &&
                        MediaQuery.sizeOf(context).width >= 350 &&
                        !stacksForText(context) &&
                        BesideMeTile.isOffered)
                      const BesideMeButton(),
                    _BrushButton(
                      isOn: space.isPainting.value,
                      onTap: () => space.isPainting.value
                          ? space.stopPainting()
                          : space.startPainting(),
                    ),
                  ],
                );
              }),
            ),
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (context) => Padding(
              padding: EdgeInsets.symmetric(
                horizontal: CalendarPaper.marginOf(context),
              ),
              child: const DutyWeekdays(),
            ),
          ),
          DutyMonths(today: today, onDay: onDay),
          const _Inset(child: _Legend()),
          _Inset(child: DDayCard(onDay: onDay)),
          const _Inset(child: CalendarFoot()),
        ],
      ),
    );
  }
}

/// Comes a little further in on a paper, from its edges.
class _Inset extends StatelessWidget {
  const _Inset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: CalendarPaper.insetOf(context)),
    child: child,
  );
}

class _BrushButton extends StatelessWidget {
  const _BrushButton({required this.isOn, required this.onTap});

  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      toggled: isOn,
      enabled: true,
      label: '칠해서 입력',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isOn ? AppColors.main : colors.text,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.brush_rounded,
                size: 18,
                color: isOn ? AppColors.white : colors.canvas,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final style = TextStyle(
      color: colors.muted,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    Widget entry(Gradient gradient, double width, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Container(
          width: width,
          height: 8,
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        Flexible(child: Text(text, style: style)),
      ],
    );
    final marks = Obx(() {
      final isPainting = Get.find<DutySpaceController>().isPainting.value;
      final friend = isPainting ? null : friendBesideMe();
      if (friend != null) {
        return Wrap(
          spacing: 12,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            BesideMeChip(friend),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    border: Border.all(color: duty.ok, width: 2),
                    borderRadius: BorderRadius.circular(4.5),
                  ),
                ),
                Flexible(child: Text('같이 쉬는 날', style: style)),
              ],
            ),
          ],
        );
      }
      return Wrap(
        spacing: 12,
        runSpacing: 2,
        children: [
          entry(
            LinearGradient(colors: [duty.night.bottom, duty.off.bottom]),
            18,
            '회복 오프',
          ),
          entry(
            LinearGradient(colors: [duty.warn, duty.warn]),
            14,
            '휴식 11시간 미만',
          ),
        ],
      );
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 14, 0),
      child: stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [marks, const _LayersButton()],
            )
          : Row(
              children: [
                Expanded(child: marks),
                const SizedBox(width: 6),
                const _LayersButton(),
              ],
            ),
    );
  }
}

/// Says what the month shows besides duties, and changes it.
class _LayersButton extends StatelessWidget {
  const _LayersButton();

  static String _words(CalendarViewController calendar, {required bool own}) {
    final layers = calendar.layers;
    final shown = [
      if (layers.any)
        '${calendar.showsBookmarksOnly ? '북마크한' : '모든'} '
            '${layers.contains(CalendarLayer.eventDays) || layers.contains(CalendarLayer.recruitment) ? '행사' : '공고'}',
      if (own) '내 일정',
    ];
    return shown.isEmpty ? '일정 숨김' : shown.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final calendar = Get.find<CalendarViewController>();
    final device = Get.find<DutySpaceController>().deviceCalendar;
    // The sheet is not written on the calendar's paper.
    void open() =>
        unawaited(CalendarLayersSheet.show(Navigator.of(context).context));
    return Obx(() {
      final text = _words(calendar, own: device.isOn);
      return Semantics(
        button: true,
        label: '$text, 달력에 보일 것 고르기',
        excludeSemantics: true,
        onTap: open,
        child: InkWell(
          onTap: open,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 17,
                  color: colors.muted,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
