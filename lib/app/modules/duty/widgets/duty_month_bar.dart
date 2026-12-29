import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The month the duty space is on, or its year, and the ways to another. It
/// is the same on every page of the space.
class DutyMonthBar extends StatelessWidget {
  const DutyMonthBar({
    super.key,
    required this.today,
    this.isYearly = false,
    this.trailing,
  });

  final DateTime today;
  final bool isYearly;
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
        final hasToday = isYearly
            ? month.year == today.year
            : DateUtils.isSameMonth(month, today);
        void step(int by) => calendar.showDay(
          calendar.selectedDayIn(
            DateUtils.addMonthsToMonthDate(month, isYearly ? by * 12 : by),
          ),
          animate: animate,
        );
        return Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: isYearly
                    ? Semantics(
                        header: true,
                        child: _Label('${month.year}년', null),
                      )
                    : Semantics(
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
            if (!hasToday)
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
                  isYearly ? '올해' : '오늘',
                  semanticsLabel: isYearly ? '올해로' : '오늘이 있는 달로',
                ),
              ),
            _Arrow(
              icon: Icons.chevron_left_rounded,
              label: isYearly ? '이전 해' : '이전 달',
              onTap: () => step(-1),
            ),
            _Arrow(
              icon: Icons.chevron_right_rounded,
              label: isYearly ? '다음 해' : '다음 달',
              onTap: () => step(1),
            ),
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

class _Label extends StatelessWidget {
  const _Label(this.text, this.year);

  final String text;

  /// Smaller beside a month that can be changed.
  final String? year;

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
                  if (year case final year?)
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
            if (year != null)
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
  const _Arrow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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
        width: 40,
        height: 44,
        child: Icon(icon, size: 24, color: context.colors.secondaryText),
      ),
    ),
  );
}
