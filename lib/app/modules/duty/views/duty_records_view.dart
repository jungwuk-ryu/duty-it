import 'dart:async';

import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_month.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_bar.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/records/export_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/month_rest.dart';
import 'package:duty_it/app/modules/duty/widgets/records/month_rhythm.dart';
import 'package:duty_it/app/modules/duty/widgets/records/rest_guard.dart';
import 'package:duty_it/app/modules/duty/widgets/records/year_records.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What a month or a year of the roster adds up to.
class DutyRecordsView extends StatefulWidget {
  const DutyRecordsView({super.key});

  @override
  State<DutyRecordsView> createState() => _DutyRecordsViewState();
}

class _DutyRecordsViewState extends State<DutyRecordsView> {
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  final _calendar = Get.find<CalendarViewController>();
  final _scroll = ScrollController();
  late final StreamSubscription<bool> _spans;

  @override
  void initState() {
    super.initState();
    _space.scrollToTop = _scrollToTop;
    // The other view starts at its beginning.
    _spans = _space.isYearly.listen((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    if (_space.scrollToTop == _scrollToTop) _space.scrollToTop = null;
    unawaited(_spans.cancel());
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_scroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// The brush is on the calendar.
  void _fill() {
    Get.find<MainViewController>().changeTab(MainViewController.dutyCalendar);
    _space.startPainting();
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final today = AppUtils.calendarDay(now);
      final isYearly = _space.isYearly.value;
      return CustomScrollView(
        controller: _scroll,
        slivers: [
          DuitTopAppBarSliver(
            child: HomeAppBar(section: '근무', middle: DutySyncChip.of(context)),
          ),
          SliverToBoxAdapter(
            child: AdaptiveContent(
              maxWidth: 1280,
              avoidFold: CardColumns.besideFold(context) == null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  DutySpanBar(
                    title: '기록',
                    isYearly: isYearly,
                    span: _SpanSwitch(
                      isYearly: isYearly,
                      onChanged: (value) => _space.isYearly.value = value,
                    ),
                  ),
                  if (isYearly)
                    YearRecords(
                      year: _calendar.currentDate.year,
                      today: today,
                      onFill: _fill,
                    )
                  else
                    _month(now, today),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24,
            ),
          ),
        ],
      );
    }),
  );

  Widget _month(DateTime now, DateTime today) {
    final month = AppUtils.calendarDay(
      DateUtils.dateOnly(_calendar.currentDate).copyWith(day: 1),
    );
    final summary = DutyMonthSummary.of(_store.roster.value, month);
    return CardColumns(
      key: ValueKey(month),
      children: [
        // Two days say nothing about a month.
        if (!summary.isStarted)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DutyCard(
              title: summary.isEmpty
                  ? '${month.month}월 근무표 없음'
                  : '${month.month}월은 아직 ${summary.knownDays}일만 채움',
              note: '한 달 리듬 · 쉬는 날 · 회복 시간',
              child: MonthFillers(
                isAhead: month.isAfter(today),
                onPaint: _fill,
              ),
            ),
          )
        else ...[
          MonthRhythm(month: month, today: today),
          MonthRest(month: month),
          RestGuard(month: month, now: now),
        ],
        DiaryMonth(month: month, now: now),
        if (summary.isStarted)
          ExportCard(
            from: month,
            to: DateTime.utc(month.year, month.month + 1, 0),
          ),
      ],
    );
  }
}

/// A month or the whole year.
class _SpanSwitch extends StatelessWidget {
  const _SpanSwitch({required this.isYearly, required this.onChanged});

  final bool isYearly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: MediaQuery.textScalerOf(context).scale(98).clamp(98, 132),
    child: AppSegmentedControl(
      isCompact: true,
      segments: const [
        AppSegment(value: false, label: '월간', semanticLabel: '월간 기록'),
        AppSegment(value: true, label: '연간', semanticLabel: '연간 기록'),
      ],
      selected: isYearly,
      onSelected: onChanged,
    ),
  );
}
