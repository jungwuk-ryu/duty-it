import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_rest_check.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/wish_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Takes up the brush on [month], which may not be the one on screen.
void _paint(DateTime month) {
  final calendar = Get.find<CalendarViewController>();
  if (!DateUtils.isSameMonth(calendar.currentDate, month)) {
    calendar.showDay(month);
  }
  Get.find<DutySpaceController>().startPainting();
}

/// For somebody who starts out: brings the roster in from where it is now.
class FirstRosterCard extends StatelessWidget {
  const FirstRosterCard({super.key});

  /// Whether [roster] holds no more than somebody would try out.
  static bool isFor(DutyRoster roster) =>
      roster.days.values.where((day) => day.typeId != null).length <= 2;

  @override
  Widget build(BuildContext context) => DutyCard(
    title: '근무표가 어디에 있나요?',
    child: Column(
      spacing: 4,
      children: [
        RecordLink(
          icon: Icons.photo_library_outlined,
          title: '쓰던 달력 앱에 있어요',
          onTap: () => unawaited(bringInDuties()),
        ),
        RecordLink(
          icon: Icons.edit_calendar_rounded,
          title: '폰 캘린더에 적어 뒀어요',
          onTap: () => unawaited(bringInDuties(source: ImportSource.phone)),
        ),
        RecordLink(
          icon: Icons.document_scanner_outlined,
          title: '종이나 단톡방에 있어요',
          onTap: () => unawaited(bringInDuties(source: ImportSource.photo)),
        ),
        RecordLink(
          icon: Icons.brush_rounded,
          title: '아직 없어요',
          onTap: Get.find<DutySpaceController>().startPainting,
        ),
      ],
    ),
  );
}

/// A month with nothing in it yet, and the ways to fill it.
class EmptyMonthCard extends StatelessWidget {
  const EmptyMonthCard({super.key, required this.month, required this.now});

  final DateTime month;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final first = DateTime.utc(month.year, month.month);
    final isAhead = first.isAfter(now);
    return DutyCard(
      title: '${month.month}월 근무표가 아직 없어요',
      note: '근무표 사진에서 내 줄만 누르면 한 달이 채워져요',
      child: MonthFillers(
        isAhead: isAhead,
        onPaint: () => _paint(month),
        // Days are asked for before the month is announced.
        onWish: isAhead
            ? () => unawaited(WishSheet.show(context, first))
            : null,
      ),
    );
  }
}

/// The ways to fill a month.
class MonthFillers extends StatelessWidget {
  const MonthFillers({
    super.key,
    required this.isAhead,
    required this.onPaint,
    this.onWish,
  });

  /// Whether the month has not begun: no other calendar has it yet then.
  final bool isAhead;
  final VoidCallback onPaint;
  final VoidCallback? onWish;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      DutyCardButton(
        icon: Icons.document_scanner_outlined,
        label: '사진으로 넣기',
        onTap: () => unawaited(bringInDuties(source: ImportSource.photo)),
      ),
      DutyCardButton(
        icon: Icons.brush_rounded,
        label: '칠해서 채우기',
        onTap: onPaint,
      ),
      if (onWish case final onWish?)
        DutyCardButton(
          icon: Icons.favorite_border_rounded,
          label: '희망 오프',
          onTap: onWish,
        ),
      if (!isAhead)
        DutyCardButton(
          icon: Icons.photo_library_outlined,
          label: '캡처로 옮겨오기',
          onTap: () => unawaited(bringInDuties()),
        ),
    ],
  );
}

/// The month the ward has not announced yet: the days asked for and until when
/// that can be done.
class NextMonthCard extends StatelessWidget {
  const NextMonthCard({super.key, required this.month, required this.now});

  final DateTime month;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final wishes = [
        for (final day in DutyRoster.daysOf(month))
          if (roster.wishes.contains(day)) day,
      ];
      final deadline = store.wishDeadlines[month];
      final left = deadline?.difference(AppUtils.calendarDay(now)).inDays;
      // Wards announce the next month in the second half of this one, or once
      // nobody can ask for days any more.
      final isDue = now.day >= 15 || (left != null && left < 0);
      return RecordSection(
        title: '${month.month}월 근무표',
        aside: '입력 전',
        children: [
          _Line(
            badge: switch (left) {
              null => null,
              0 => const DutyBadge('오늘 마감'),
              < 0 => null,
              _ => DutyBadge('D-$left'),
            },
            switch (left) {
              null => '희망 오프를 표시해 두면 근무표가 나왔을 때 견줘 드려요',
              < 0 when wishes.isEmpty => '희망 오프 신청이 끝났어요',
              < 0 => '희망 오프 신청이 끝났어요. 근무표가 나오면 견줘 드려요',
              _ => '희망 오프 신청 마감 · ${DutyWords.dateWithWeekday(deadline!)}',
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final day in wishes) _WishChip(day),
              DutyCardButton(
                icon: Icons.favorite_border_rounded,
                label: wishes.isEmpty ? '쉬고 싶은 날 고르기' : '고치기',
                onTap: () => unawaited(WishSheet.show(context, month)),
              ),
            ],
          ),
          if (isDue) ...[
            const SizedBox(height: 14),
            AppNormalButton(
              text: '근무표 사진으로 ${month.month}월 채우기',
              onTap: () => unawaited(bringInDuties(source: ImportSource.photo)),
            ),
          ],
        ],
      );
    });
  }
}

/// What a card begins with: how things stand, after a [badge] if there is one.
class _Line extends StatelessWidget {
  const _Line(this.text, {this.badge});

  final String text;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ?badge,
      Text(
        AppUtils.keepWords(text),
        semanticsLabel: text,
        style: TextStyle(
          color: context.colors.secondaryText,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    ],
  );
}

/// The month after this one once something of it is entered: what it holds, how
/// many of the days asked for came through, and where it leaves too little time
/// to recover.
class MonthAheadCard extends StatelessWidget {
  const MonthAheadCard({
    super.key,
    required this.month,
    this.isOnScreen = false,
  });

  final DateTime month;

  /// Whether the calendar above shows it.
  final bool isOnScreen;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final summary = DutyMonthSummary.of(roster, month);
      final left = summary.days - summary.knownDays;
      final facts = [?_wishes(roster), ?_shortRests(roster)];
      final buttons = [
        if (left > 0)
          DutyCardButton(
            icon: Icons.brush_rounded,
            label: '이어서 채우기',
            onTap: () => _paint(month),
          )
        else if (!isOnScreen)
          DutyCardButton(
            icon: Icons.calendar_month_rounded,
            label: '${month.month}월 보기',
            onTap: () => Get.find<CalendarViewController>().showDay(month),
          ),
        // A training is known long before the rest is announced.
        if (!summary.isStarted)
          DutyCardButton(
            icon: Icons.favorite_border_rounded,
            label: '희망 오프',
            onTap: () => unawaited(WishSheet.show(context, month)),
          ),
      ];
      return RecordSection(
        title: '${month.month}월 근무표',
        aside: left == 0
            ? '다음 달 준비 끝'
            : '${summary.days}일 중 ${summary.knownDays}일 입력',
        children: [
          if (left == 0) ...[
            _Line(
              '근무 ${summary.workDays}일 · 쉬는 날 ${summary.restDays}일',
              badge: const DutyBadge('입력 완료', isGood: true),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (final type in _typesOf(roster, summary))
                _TypeCount(type, summary.countOf(type)),
            ],
          ),
          if (facts.isNotEmpty) const SizedBox(height: 6),
          for (final (index, fact) in facts.indexed)
            RecordFact(
              icon: fact.icon,
              tone: fact.tone,
              label: fact.label,
              value: fact.value,
              isLast: index == facts.length - 1,
            ),
          if (buttons.isNotEmpty) ...[
            SizedBox(height: facts.isEmpty ? 14 : 6),
            Wrap(spacing: 8, runSpacing: 8, children: buttons),
          ],
        ],
      );
    });
  }

  static List<DutyType> _typesOf(DutyRoster roster, DutyMonthSummary summary) =>
      [for (final id in summary.typeIds) ?roster.types[id]]
        ..sort(DutyType.compare);

  static String _days(Iterable<String> days) {
    const most = 3;
    return days.length <= most
        ? days.join(', ')
        : '${days.take(most).join(', ')} 외 ${days.length - most}일';
  }

  /// What became of the days asked for.
  _Fact? _wishes(DutyRoster roster) {
    final asked = [
      for (final day in DutyRoster.daysOf(month))
        if (roster.wishes.contains(day)) day,
    ];
    if (asked.isEmpty) return null;
    final open = asked.where((day) => roster.typeOn(day) == null).length;
    final denied = [
      for (final day in asked)
        if (roster.typeOn(day) case final type? when !type.isOff)
          '${DutyWords.shortDate(day)} ${type.name}',
    ];
    final granted = asked.length - open - denied.length;
    return (
      icon: Icons.favorite_rounded,
      tone: denied.isEmpty && open == 0 ? FactTone.good : FactTone.plain,
      label: denied.isEmpty && open == 0
          ? '희망 오프 ${asked.length}일 모두 반영'
          : '희망 오프 ${asked.length}일 중 $granted일 반영',
      value: denied.isNotEmpty
          ? _days(denied)
          : open > 0
          ? '$open일은 아직 비어 있어요'
          : '',
    );
  }

  _Fact? _shortRests(DutyRoster roster) {
    final gaps = DutyRestCheck.of(roster, month).gaps;
    if (gaps.isEmpty) return null;
    return (
      icon: null,
      tone: FactTone.short,
      label: '쉬는 시간이 짧은 근무 ${gaps.length}번',
      value: _days([
        for (final gap in gaps)
          '${DutyWords.shortDate(gap.after.day)} ${gap.after.type.name}',
      ]),
    );
  }
}

typedef _Fact = ({IconData? icon, FactTone tone, String label, String value});

class _TypeCount extends StatelessWidget {
  const _TypeCount(this.type, this.count);

  final DutyType type;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${type.name} $count${type.isOff ? '일' : '번'}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        DutyTile(type, size: 26),
        Text(
          '$count',
          style: TextStyle(
            color: context.colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.4,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _WishChip extends StatelessWidget {
  const _WishChip(this.day);

  final DateTime day;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(9, 6, 11, 6),
    decoration: BoxDecoration(
      color: context.colors.accentSurface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Icon(Icons.favorite_rounded, size: 14, color: context.colors.accent),
        Text(
          '${DutyWords.shortDate(day)} ${AppUtils.weekDay2Text(day.weekday)}',
          style: TextStyle(
            color: context.colors.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}
