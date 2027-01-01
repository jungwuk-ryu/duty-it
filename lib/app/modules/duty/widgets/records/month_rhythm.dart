import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_month_words.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/duty/widgets/records/count_rows.dart';
import 'package:duty_it/app/modules/duty/widgets/records/month_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/records/pay_records.dart';
import 'package:duty_it/app/modules/duty/widgets/records/payslip_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the month was like: how it went, how often each duty came up against
/// how often it usually does, and what it adds up to.
class MonthRhythm extends StatelessWidget {
  const MonthRhythm({super.key, required this.month, required this.today});

  final DateTime month;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    final space = Get.find<DutySpaceController>();
    return Obx(() {
      final roster = store.roster.value;
      final summary = DutyMonthSummary.of(roster, month);
      final average = DutyMonthReference.average(roster, month);
      final previous = DutyMonthReference.previous(roster, month);
      final comparesPrevious = space.comparesPrevious.value;
      final reference = comparesPrevious ? previous : average;
      final picked = space.pickedCount.value;
      final others = [
        for (final type in roster.types.values)
          if (summary.countOf(type) > 0 &&
              !DutyCount.values.any((count) => count.typeId == type.id))
            type,
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final empty = summary.days - summary.knownDays;
      return RecordSection(
        title: '${month.month}월 리듬',
        aside: '근무 ${summary.workDays}일 · 쉬는 날 ${summary.restDays}일',
        children: [
          RecordHeadline(DutyMonthWords.headline(summary, reference)),
          const SizedBox(height: 10),
          MonthStrip(
            roster: roster,
            month: month,
            today: today,
            picked: picked,
          ),
          if (empty > 0) RecordNote('비어 있는 날이 $empty일 있어요. 채우면 더 정확해요', top: 8),
          const RecordDivider(),
          _Comparison(
            average: average,
            previous: previous,
            comparesPrevious: comparesPrevious,
            onChanged: (value) => space.comparesPrevious.value = value,
          ),
          const SizedBox(height: 4),
          CountRows(
            summary: summary,
            reference: reference,
            picked: picked,
            onPick: (count) => space.pickedCount.value = count,
          ),
          _PickedDays(roster: roster, month: month, picked: picked),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final type in others)
                  _OtherCount(
                    tile: DutyTile(type, size: 24),
                    text: [
                      '${type.name} ${summary.countOf(type)}',
                      if (summary.standbyMinutesOf(type) case final minutes
                          when minutes > 0)
                        '${DutyWords.length(minutes)} 근무',
                    ].join(' · '),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          PayRecords.month(roster: roster, month: summary, today: today),
          const RecordDivider(space: 8),
          RecordLink(
            icon: Icons.receipt_long_outlined,
            title: '급여명세서 맞춰 보기',
            note: '적힌 횟수를 넣으면 다른 곳을 찾아드려요',
            onTap: () => unawaited(PayslipSheet.show(context, month)),
          ),
        ],
      );
    });
  }
}

/// What the lines in the bars are, and the choice between the two.
class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.average,
    required this.previous,
    required this.comparesPrevious,
    required this.onChanged,
  });

  final DutyMonthReference? average;
  final DutyMonthReference? previous;
  final bool comparesPrevious;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    // Nothing to hold the month against, either way.
    if (average == null && previous == null) {
      return RecordLink(
        icon: Icons.photo_library_outlined,
        title: '지난달까지 채우면 견줄 수 있어요',
        note: '쓰던 달력을 캡처해서 한 번에 옮겨 와요',
        onTap: () => unawaited(bringInDuties()),
      );
    }
    final words = switch ((comparesPrevious, average, previous)) {
      (true, _, final previous?) => '세로선은 ${previous.previousMonth!.month}월이에요',
      (true, _, null) => '지난달이 비어 있어요',
      (false, final average?, _) => '세로선은 ${average.months}달 평균이에요',
      (false, null, _) => '두 달을 채우면 평균과 견줄 수 있어요',
    };
    final note = Text(
      words,
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.45),
    );
    final choice = SizedBox(
      width: MediaQuery.textScalerOf(context).scale(136),
      child: AppSegmentedControl(
        isCompact: true,
        segments: const [
          AppSegment(value: false, label: '평균', semanticLabel: '평균과 비교'),
          AppSegment(value: true, label: '지난달', semanticLabel: '지난달과 비교'),
        ],
        selected: comparesPrevious,
        onSelected: onChanged,
      ),
    );
    if (stacksForText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [note, choice],
      );
    }
    return Row(
      spacing: 10,
      children: [
        Expanded(child: note),
        choice,
      ],
    );
  }
}

/// The days of the row that was tapped.
class _PickedDays extends StatelessWidget {
  const _PickedDays({
    required this.roster,
    required this.month,
    required this.picked,
  });

  final DutyRoster roster;
  final DateTime month;
  final DutyCount? picked;

  @override
  Widget build(BuildContext context) {
    final picked = this.picked;
    final days = picked == null
        ? ''
        : DutyWords.dayList(picked.daysIn(roster, month));
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        liveRegion: true,
        child: Text.rich(
          picked == null
              ? const TextSpan(text: '줄을 누르면 날짜가 보여요')
              : days.isEmpty
              ? TextSpan(
                  text:
                      '${month.month}월에는 ${picked.label}'
                      '${KoreanParticle.subject(picked.label)} 없어요',
                )
              : TextSpan(
                  text: '${picked.label} ',
                  children: [
                    TextSpan(
                      text: days,
                      style: TextStyle(
                        color: context.colors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 13,
            height: 1.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _OtherCount extends StatelessWidget {
  const _OtherCount({required this.tile, required this.text});

  final Widget tile;
  final String text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          // Its name follows.
          ExcludeSemantics(child: tile),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
