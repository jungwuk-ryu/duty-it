import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/duty/duty_year_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/export_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/off_quota_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/pay_records.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/records/rest_together_section.dart';
import 'package:duty_it/app/modules/duty/widgets/records/year_map.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_year_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The whole year: a map of its days, the days off it still owes, how its
/// holidays went, and when it was longest and most.
class YearRecords extends StatelessWidget {
  const YearRecords({
    super.key,
    required this.year,
    required this.today,
    required this.onFill,
  });

  final int year;
  final DateTime today;

  /// Goes to where the roster is filled in.
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    final space = Get.find<DutySpaceController>();
    return Obx(() {
      final roster = store.roster.value;
      final summary = DutyYearSummary.of(
        roster,
        year,
        monthlyOffDays: store.monthlyOffDays.value,
      );
      final focus = space.yearFocus.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!summary.isEmpty)
            _FocusBar(
              focus: focus,
              onChanged: (value) => space.yearFocus.value = value,
            ),
          CardColumns(
            key: ValueKey(year),
            children: [
              _MapCard(
                roster: roster,
                year: summary,
                focus: focus,
                today: today,
                onFill: onFill,
              ),
              if (!summary.isEmpty) ...[
                if (summary.complete.isNotEmpty) _OffAccount(year: summary),
                _Holidays(roster: roster, year: summary),
                _Longest(year: summary),
                if (summary.knownDays >= 28) _Weekdays(year: summary),
                if (FriendService.current != null)
                  RestTogetherSection(year: year, today: today),
                ExportCard(
                  from: DateTime.utc(year),
                  to: DateTime.utc(year, 12, 31),
                ),
              ],
            ],
          ),
        ],
      );
    });
  }
}

/// What the map is looked at for.
class _FocusBar extends StatelessWidget {
  const _FocusBar({required this.focus, required this.onChanged});

  final YearFocus focus;
  final ValueChanged<YearFocus> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Row(
        spacing: 6,
        children: [
          for (final value in YearFocus.values)
            CategoryTag(
              compact: true,
              name: value.label,
              isSelected: value == focus,
              backgroundColor: value == focus
                  ? colors.text
                  : colors.mutedSurface,
              textColor: value == focus ? colors.canvas : colors.secondaryText,
              onTap: () => onChanged(value),
            ),
        ],
      ),
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({
    required this.roster,
    required this.year,
    required this.focus,
    required this.today,
    required this.onFill,
  });

  final DutyRoster roster;
  final DutyYearSummary year;
  final YearFocus focus;
  final DateTime today;
  final VoidCallback onFill;

  void _openMonth(DateTime month) {
    final calendar = Get.find<CalendarViewController>();
    calendar.showDay(calendar.selectedDayIn(month), animate: false);
    Get.find<DutySpaceController>().isYearly.value = false;
  }

  /// A few words, the number they are about, its unit, and a line below.
  (String, String, String, String) get _headline {
    int sum(int Function(DutyMonthSummary month) value) => year.sum(value);
    final months = year.filled.length;
    final rest = sum((month) => month.restDays);
    switch (focus) {
      case YearFocus.everything:
        return (
          '일한 날 ',
          '${sum((month) => month.workDays)}',
          '일',
          '쉰 날 $rest일 · 한 주 평균 ${DutyYearWords.hoursPerWeek(year)}시간',
        );
      case YearFocus.nights:
        final nights = sum(DutyYearWords.nights);
        final most = year.top(DutyYearWords.nights);
        return (
          '나이트 ',
          '$nights',
          '번',
          nights == 0
              ? '기록한 달에는 나이트 없음'
              : '한 달 평균 ${DutyWords.average(nights / months)}번 · '
                    '가장 많은 달은 ${DutyYearWords.months(most)}, '
                    '${DutyYearWords.nights(most.first)}번',
        );
      case YearFocus.rest:
        final leave = sum((month) => month.leaveDays);
        final longest = year.longestRest;
        return (
          '쉰 날 ',
          '$rest',
          '일',
          [
            '오프 ${sum((month) => month.offDays)}일',
            if (leave > 0) '휴가 $leave일',
            if (longest != null)
              '가장 길게는 ${DutyWords.span(longest.from, longest.to, withMonth: true)}',
          ].join(' · '),
        );
      case YearFocus.redDays:
        final weekends = sum((month) => month.weekends);
        return (
          '주말·공휴일 ${sum((month) => month.knownRedDays)}일 중 ',
          '${sum((month) => month.workedRedDays)}',
          '일 근무',
          '이틀 다 쉰 주말은 $weekends번 중 '
              '${sum((month) => month.freeWeekends)}번',
        );
      case YearFocus.overtime:
        final minutes = sum((month) => month.overtimeMinutes);
        final days = sum((month) => month.overtimeDays);
        return (
          '초과 ',
          DutyWords.length(minutes),
          '',
          days == 0
              ? '초과 근무는 근무한 날에서 기록'
              : '8시간 근무로 치면 ${DutyWords.average(minutes / 480)}일치 · '
                    '기록한 날 $days일',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kinds = {
      for (final day in roster.days.keys)
        // The legend names only what is colored in.
        if (day.year == year.year &&
            (focus != YearFocus.redDays || KoreanHolidays.isRedDay(day)))
          ?roster.typeOn(day)?.kind,
    };
    final colors = context.colors;
    final isPlanned =
        year.year == today.year && year.months[today.month - 1].isStarted;
    return DutyCardFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (year.isEmpty)
            const RecordHeadline('아직 채운 달 없음')
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _BigHeadline(_headline)),
                IconButton(
                  icon: const Icon(Icons.ios_share_rounded, size: 21),
                  color: colors.secondaryText,
                  tooltip: '${year.year}년 기록 보내기',
                  onPressed: () =>
                      unawaited(ShareYearSheet.show(context, year: year.year)),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          const SizedBox(height: 6),
          YearMap(
            roster: roster,
            year: year,
            focus: focus,
            today: today,
            onMonth: _openMonth,
          ),
          const SizedBox(height: 12),
          if (year.isEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: DutyCardButton(
                icon: Icons.brush_rounded,
                label: '칠해서 채우기',
                onTap: onFill,
              ),
            )
          else ...[
            YearMapLegend(focus: focus, kinds: kinds),
            const SizedBox(height: 14),
            PayRecords.year(roster: roster, months: year.filled, today: today),
            RecordNote(
              '달을 눌러 열기'
              '${isPlanned ? ' · ${today.month}월은 근무표 기준' : ''}',
              top: 4,
            ),
          ],
        ],
      ),
    );
  }
}

class _BigHeadline extends StatelessWidget {
  const _BigHeadline(this.words);

  final (String, String, String, String) words;

  @override
  Widget build(BuildContext context) {
    final (before, number, after, note) = words;
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: before,
            children: [
              TextSpan(
                text: number,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.8,
                ),
              ),
              TextSpan(text: after),
            ],
          ),
          style: TextStyle(
            color: colors.text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -.3,
            height: 1.3,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        RecordNote(note, top: 2),
      ],
    );
  }
}

/// Days off beyond what there should be, or short of it, month by month.
class _OffAccount extends StatelessWidget {
  const _OffAccount({required this.year});

  final DutyYearSummary year;

  static String _signed(int days) => '${days > 0 ? '+' : '−'}${days.abs()}';

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final store = Get.find<DutyStore>();
    final balance = year.offBalance;
    final received = year.offQuota + balance;
    return RecordSection(
      title: '오프 통장',
      aside: offQuotaWords(store.monthlyOffDays.value),
      onAside: () =>
          unawaited(OffQuotaSheet.show(context, year.complete.last.month)),
      children: [
        RecordHeadline(
          balance == 0
              ? '기준만큼 받음'
              : '기준보다 ${balance.abs()}일 ${balance > 0 ? '더' : '덜'} 받음',
          note:
              '다 채운 ${year.complete.length}달 기준 ${year.offQuota}일, '
              '받은 오프 $received일',
        ),
        const SizedBox(height: 10),
        RecordColumns(
          hint: '달을 눌러 보기',
          color: duty.off.chart,
          below: duty.education.chart,
          columns: [
            for (final month in year.months)
              RecordColumn(
                label: '${month.month.month}',
                value: year.complete.contains(month)
                    ? month.offBalance!.toDouble()
                    : null,
                text: year.complete.contains(month) && month.offBalance != 0
                    ? _signed(month.offBalance!)
                    : null,
                spoken: year.complete.contains(month)
                    ? '${month.month.month}월 기준 ${month.offQuota}일, 받은 오프 ${month.offDays}일'
                    : '${month.month.month}월은 아직 다 채우지 않음',
              ),
          ],
        ),
      ],
    );
  }
}

/// Which holidays were worked, to go by when asking for days off.
class _Holidays extends StatelessWidget {
  const _Holidays({required this.roster, required this.year});

  final DutyRoster roster;
  final DutyYearSummary year;

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: DutyYearWords.holidaysAsText(year, roster)),
    );
    AppUtils.showSnackBar('복사했어요. 이름 없이 날짜와 근무만 담겨요');
  }

  @override
  Widget build(BuildContext context) {
    final groups = year.holidayGroups(roster);
    if (groups.isEmpty) return const SizedBox.shrink();
    final days = [for (final group in groups) ...group.days];
    final worked = days.where((day) => roster.typeOn(day)!.isShift).length;
    return RecordSection(
      title: '공휴일',
      aside: '대체공휴일까지 ${days.length}일',
      children: [
        RecordHeadline(
          worked == 0 ? '모두 쉬었어요' : '$worked일 일했어요',
          note: '희망 오프를 낼 때의 근거',
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final rows = [
              for (final group in groups)
                _HolidayRow(roster: roster, group: group),
            ];
            final fitsTwo =
                constraints.maxWidth >=
                MediaQuery.textScalerOf(context).scale(290);
            if (!fitsTwo) return Column(children: rows);
            return Column(
              children: [
                for (var i = 0; i < rows.length; i += 2)
                  Row(
                    spacing: 16,
                    children: [
                      Expanded(child: rows[i]),
                      Expanded(
                        child: i + 1 < rows.length
                            ? rows[i + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DutyCardButton(
            icon: Icons.copy_rounded,
            label: '글로 복사',
            onTap: () => unawaited(_copy()),
          ),
        ),
      ],
    );
  }
}

class _HolidayRow extends StatelessWidget {
  const _HolidayRow({required this.roster, required this.group});

  final DutyRoster roster;
  final HolidayGroup group;

  static String _dates(List<DateTime> days) {
    final from = days.first;
    final to = days.last;
    if (days.length == 1) return DutyWords.shortDate(from);
    return '${DutyWords.shortDate(from)}–'
        '${from.month == to.month ? to.day : DutyWords.shortDate(to)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: [
        group.name,
        for (final day in group.days)
          '${DutyWords.date(day)} ${roster.typeOn(day)!.name}',
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  Text(
                    _dates(group.days),
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      height: 1.4,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            for (final (index, day) in group.days.indexed)
              Padding(
                padding: EdgeInsets.only(left: index == 0 ? 6 : 2),
                child: DutyTile(roster.typeOn(day), size: 24),
              ),
          ],
        ),
      ),
    );
  }
}

/// When the year was at its longest and most.
class _Longest extends StatelessWidget {
  const _Longest({required this.year});

  final DutyYearSummary year;

  @override
  Widget build(BuildContext context) {
    final meals = year.sum((month) => month.skippedMeals);
    final facts = <(IconData, String, String)>[
      for (final (what, value) in DutyYearWords.highlights(year))
        (
          switch (what) {
            YearHighlight.rest => Icons.bed_outlined,
            YearHighlight.work => Icons.work_outline_rounded,
            YearHighlight.nights => Icons.bedtime_outlined,
          },
          what.label,
          value,
        ),
      if (year.longestOvertime case final overtime?)
        (
          Icons.schedule_rounded,
          '초과가 가장 길던 날',
          '${DutyWords.date(overtime.day)}, '
              '${DutyWords.length(overtime.minutes)}',
        ),
      if (meals > 0) (Icons.restaurant_rounded, '식사를 못 한 날', '$meals일'),
    ];
    if (facts.isEmpty) return const SizedBox.shrink();
    return RecordSection(
      title: '가장 길고 많았던 때',
      children: [
        for (final (index, (icon, label, value)) in facts.indexed)
          RecordFact(
            icon: icon,
            label: label,
            value: value,
            isLast: index == facts.length - 1,
          ),
      ],
    );
  }
}

/// How often each day of the week was free.
class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.year});

  final DutyYearSummary year;

  /// From Monday, as the numbers are kept from Sunday.
  static const _order = [1, 2, 3, 4, 5, 6, 0];
  static const _names = ['일', '월', '화', '수', '목', '금', '토'];

  @override
  Widget build(BuildContext context) {
    int rest(int weekday) => year.sum((month) => month.restByWeekday[weekday]);
    int known(int weekday) =>
        year.sum((month) => month.knownByWeekday[weekday]);
    final shares = {
      for (final weekday in _order)
        weekday: known(weekday) == 0 ? 0.0 : rest(weekday) / known(weekday),
    };
    final highest = shares.values.reduce(math.max);
    final lowest = shares.values.reduce(math.min);
    String name(int weekday) => '${_names[weekday]}요일';
    List<int> at(double share) => [
      for (final weekday in _order)
        if (shares[weekday] == share) weekday,
    ];
    final most = at(highest);
    final least = at(lowest);
    return RecordSection(
      title: '요일마다 쉰 비율',
      children: [
        if (highest == lowest)
          const RecordHeadline('어느 요일이나 똑같음')
        else
          RecordHeadline(
            '${most.map(name).join('과 ')}에 가장 자주 쉬었어요',
            note: '가장 드물게 쉰 날은 ${least.map(name).join('과 ')}',
          ),
        const SizedBox(height: 10),
        RecordColumns(
          hint: '요일을 눌러 횟수 보기',
          color: DutyColors.of(context).off.chart,
          extent: 72,
          columns: [
            for (final weekday in _order)
              RecordColumn(
                label: _names[weekday],
                value: shares[weekday],
                text: shares[weekday] == highest || shares[weekday] == lowest
                    ? '${(shares[weekday]! * 100).round()}%'
                    : null,
                spoken:
                    '${name(weekday)} ${known(weekday)}번 중 '
                    '${rest(weekday)}번 쉬었어요, '
                    '${(shares[weekday]! * 100).round()}%',
              ),
          ],
        ),
      ],
    );
  }
}
