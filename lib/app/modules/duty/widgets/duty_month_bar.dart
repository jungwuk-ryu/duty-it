import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Goes [by] as many months from the one the duty space is on.
void _step(BuildContext context, int by) {
  final calendar = Get.find<CalendarViewController>();
  calendar.showDay(
    calendar.selectedDayIn(
      DateUtils.addMonthsToMonthDate(calendar.currentDate, by),
    ),
    animate: !MediaQuery.disableAnimationsOf(context),
  );
}

/// The month the duty space is on, and the ways to another.
class DutyMonthBar extends StatelessWidget {
  const DutyMonthBar({
    super.key,
    required this.today,
    this.choosesDay = false,
    this.trailing,
  });

  final DateTime today;

  /// Whether one day of the month is always told of, which can be another than
  /// today in the same month.
  final bool choosesDay;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final calendar = Get.find<CalendarViewController>();
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
      child: Obx(() {
        final month = calendar.currentDate;
        return Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  button: true,
                  header: true,
                  hint: '다른 달 보기',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: calendar.showDateSelectionBottomModal,
                    child: _Label('${month.month}월', '${month.year}'),
                  ),
                ),
              ),
            ),
            // The arrows keep their place, for a finger that steps through
            // the months.
            if (choosesDay
                ? !calendar.isTodaySelected
                : !DateUtils.isSameMonth(month, today))
              TextButton(
                onPressed: () => calendar.showToday(animate: animate),
                style: TextButton.styleFrom(
                  shape: const StadiumBorder(),
                  backgroundColor: colors.mutedSurface,
                  foregroundColor: colors.text,
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  '오늘',
                  semanticsLabel: choosesDay ? '오늘로' : '오늘이 있는 달로',
                ),
              ),
            _Arrow.back(label: '이전 달', onTap: () => _step(context, -1)),
            _Arrow.on(label: '다음 달', onTap: () => _step(context, 1)),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 2),
              trailing,
            ],
          ],
        );
      }),
    );
  }
}

/// The head of a page about a month or its year: what the page is, how much
/// of time it is about, and which.
class DutySpanBar extends StatelessWidget {
  const DutySpanBar({
    super.key,
    required this.title,
    required this.isYearly,
    required this.span,
  });

  final String title;
  final bool isYearly;

  /// Changes between a month and the year.
  final Widget span;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final calendar = Get.find<CalendarViewController>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
      // Which month goes below on a small phone or in large letters.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                span,
              ],
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Obx(() {
              final month = calendar.currentDate;
              final label = Text(
                isYearly ? '${month.year}년' : '${month.year}년 ${month.month}월',
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Arrow.back(
                    label: isYearly ? '이전 해' : '이전 달',
                    width: 36,
                    onTap: () => _step(context, isYearly ? -12 : -1),
                  ),
                  if (isYearly)
                    label
                  else
                    Semantics(
                      button: true,
                      hint: '다른 달 보기',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: calendar.showDateSelectionBottomModal,
                        child: ConstrainedBox(
                          // The arrows stay where they are from month to
                          // month.
                          constraints: const BoxConstraints(
                            minWidth: 86,
                            minHeight: 44,
                          ),
                          child: Center(widthFactor: 1, child: label),
                        ),
                      ),
                    ),
                  _Arrow.on(
                    label: isYearly ? '다음 해' : '다음 달',
                    width: 36,
                    onTap: () => _step(context, isYearly ? 12 : 1),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, this.year);

  final String text;

  /// Smaller beside it.
  final String year;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isWide = AdaptiveLayout.isWideWindow(context);
    // The largest text makes room for the buttons beside.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Text.rich(
              TextSpan(
                text: text,
                children: [
                  TextSpan(
                    text: ' $year',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: isWide ? 17 : 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              style: TextStyle(
                color: colors.text,
                fontSize: isWide ? 30 : 26,
                fontWeight: FontWeight.w800,
                letterSpacing: isWide ? -1 : -.8,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: colors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow.back({required this.label, required this.onTap, this.width = 40})
    : icon = Icons.chevron_left_rounded;
  const _Arrow.on({required this.label, required this.onTap, this.width = 40})
    : icon = Icons.chevron_right_rounded;

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox(
        width: width,
        height: 44,
        child: Icon(icon, size: 24, color: context.colors.secondaryText),
      ),
    ),
  );
}
