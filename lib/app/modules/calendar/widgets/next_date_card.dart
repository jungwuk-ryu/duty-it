import 'dart:async';

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/next_date.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/sky_button.dart';
import 'package:duty_it/app/modules/duty/widgets/sky_card.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How long until the next date that somebody without a roster waits for,
/// under the sky of the hour, as the card with the next duty is for a nurse.
/// It is there at all times, so that the calendar under it stays where it is.
class NextDateCard extends StatelessWidget {
  const NextDateCard({
    super.key,
    required this.onDay,
    this.margin = const EdgeInsets.fromLTRB(12, 6, 12, 16),
  });

  /// The day of the date was asked for.
  final ValueChanged<DateTime> onDay;
  final EdgeInsets margin;

  /// How high it is, without its margin, in text of the usual size.
  static const height = 76.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: DutyClock(
      builder: (context, now) => Obx(() {
        final schedule = HomeWidgetService.current?.schedule.value;
        final applications = CandidacyBook.current?.candidacies.value;
        final next = NextDate.after(
          now,
          closes: [
            if (schedule != null)
              for (final (item, closes) in schedule.closing(now.seoulInstant))
                if (item.isEvent || applications?[item.id]?.hasApplied != true)
                  (item, closes),
          ],
          known: CustomCalendarController.knownEntries(),
        );
        final sky = DutySky.at(now);
        return SkyFrame(
          sky: sky,
          child: SkyInk(
            sky: sky,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.6,
              child: switch ((next, schedule)) {
                (final next?, _) => _Line(
                  sky: sky,
                  title: next.title,
                  detail: next.detail,
                  label: next.label,
                  left: next.leftAt(now),
                  onTap: () => onDay(next.day),
                ),
                // Not known yet, or not to be had right now.
                (null, null) => _Line(
                  sky: sky,
                  title: DutyWords.date(now),
                  detail: [
                    '${AppUtils.weekDay2Text(now.weekday)}요일',
                    ?KoreanHolidays.nameOf(AppUtils.calendarDay(now)),
                  ].join(' · '),
                ),
                (null, final schedule?) => _Line(
                  sky: sky,
                  title: '다가오는 마감 없음',
                  detail: schedule.isSignedIn
                      ? '행사와 공고를 북마크하면 표시'
                      : '로그인하고 북마크하면 표시',
                  button: schedule.isSignedIn
                      ? SkyButton(
                          sky: sky,
                          icon: Icons.search_rounded,
                          label: '찾기',
                          semanticLabel: '행사 찾기',
                          onTap: () => MainViewController.showTab(
                            MainViewController.events,
                          ),
                        )
                      : SkyButton(
                          sky: sky,
                          icon: Icons.login_rounded,
                          label: '로그인',
                          onTap: () => unawaited(Get.toNamed(Routes.LOGIN)),
                        ),
                ),
              },
            ),
          ),
        );
      }),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({
    required this.sky,
    required this.title,
    required this.detail,
    this.label,
    this.left,
    this.onTap,
    this.button,
  });

  final DutySky sky;
  final String title;
  final String detail;
  final String? label;

  /// What is left, nothing of it on the day itself.
  final List<(int, String)>? left;
  final VoidCallback? onTap;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    // With large text what stands aside goes under the words.
    final stacks = stacksForText(context);
    final left = this.left;
    final aside = switch (left) {
      null => button,
      [] => const Text(
        '오늘',
        style: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -.6,
          height: 1.3,
        ),
      ),
      _ => SkyTimeLeft(sky: sky, label: label!, parts: left, isStacked: stacks),
    };
    final line = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: NextDateCard.height),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          SkyWords.left,
          12,
          onTap == null ? 16 : 12,
          12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkyWords(sky: sky, title: title, detail: detail),
                  if (stacks && aside != null)
                    Padding(
                      padding: EdgeInsets.only(top: button == null ? 0 : 8),
                      child: aside,
                    ),
                ],
              ),
            ),
            if (!stacks && aside != null) ...[const SizedBox(width: 10), aside],
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: sky.ink.withValues(alpha: .72),
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return line;
    return Semantics(
      button: true,
      onTapHint: '그날 보기',
      label: [
        title,
        detail,
        if (left == null || left.isEmpty)
          '오늘'
        else
          '$label ${left.map((part) => '${part.$1}${part.$2}').join(' ')}',
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: sky.ink.withValues(alpha: .06),
        child: line,
      ),
    );
  }
}
