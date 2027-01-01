import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_differences.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_gate.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_table.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_months.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_roster_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_upload.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The roster of the ward for a month, and what can be done with it.
class WardMonthSection extends StatelessWidget {
  const WardMonthSection({
    super.key,
    required this.ward,
    required this.now,
    required this.picked,
    required this.onPick,
    required this.isWhole,
    required this.onWhole,
  });

  final Ward ward;
  final DateTime now;

  /// The first day of the month looked at, null for this one.
  final DateTime? picked;
  final ValueChanged<DateTime?> onPick;

  /// Everybody has their line, however many there are.
  final bool isWhole;
  final VoidCallback onWhole;

  /// From this day on the roster of the next month may be out.
  static const _nextIsOutFrom = 15;

  @override
  Widget build(BuildContext context) {
    final today = AppUtils.calendarDay(now);
    final thisMonth = DateTime.utc(today.year, today.month);
    final month = picked ?? thisMonth;
    final (first, last) = WardMonths.of(ward, today);
    void go(int months) {
      final other = DateTime.utc(month.year, month.month + months);
      onPick(other == thisMonth ? null : other);
    }

    return RecordSection(
      title: '${WardWords.month(month, today)} 근무표',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '지난달 보기',
            onTap: month.isAfter(first) ? () => go(-1) : null,
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 달 보기',
            onTap: month.isBefore(last) ? () => go(1) : null,
          ),
        ],
      ),
      // The days run on past the edge.
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 14),
      children: [
        WardMonthGate(
          month: month,
          builder: (context, roster) => _roster(context, roster, today),
        ),
      ],
    );
  }

  Widget _roster(BuildContext context, WardRoster roster, DateTime today) {
    final month = roster.month;
    final next = DateTime.utc(today.year, today.month + 1);
    final known = [
      for (final person in roster.people)
        if (!person.roster.isEmpty || person.memberId == ward.me.id) person,
    ];
    final hasAny = known.any((person) => !person.roster.isEmpty);
    // Those the roster does not have: they came from another ward, or help
    // out.
    final missing = roster.people.length - known.length;
    final first = DutyStrip.linesIn(context, usual: 12, height: 34);
    final rows = isWhole || known.length <= first + 2
        ? known
        : known.take(first).toList();
    final asksForNext =
        month.isBefore(next) &&
        roster.isUploaded &&
        today.day >= _nextIsOutFrom &&
        !month.isBefore(DateTime.utc(today.year, today.month)) &&
        !ward.hasRosterOf(next);
    final differences = [
      ...Get.find<FriendService>().ward.differencesIn(month).keys,
    ]..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasAny) ...[
          WardMonthTable(
            month: month,
            people: rows,
            me: ward.me.id,
            today: today,
            onPerson: (person) =>
                unawaited(WardMemberSheet.show(context, person.memberId!)),
          ),
          if (rows.length < known.length)
            Center(
              child: TextButton(
                onPressed: onWhole,
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.secondaryText,
                  minimumSize: const Size(48, 48),
                ),
                child: Text('${known.length}명 모두 보기'),
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (roster.isUploaded) ...[
                _uploaded(context, roster, today),
                if (differences.isNotEmpty)
                  _Link(
                    '내 달력과 다른 날 ${differences.length}일 보기',
                    onTap: () => unawaited(
                      WardDifferencesSheet.show(context, differences),
                    ),
                  ),
              ] else
                _Missing(ward, month: month, today: today, isAlone: !hasAny),
              if (known.any((person) => !person.hasJoined))
                const RecordNote(
                  '이름을 가린 사람은 아직 안 들어왔어요. 들어오면 이름이 보이고, '
                  '근무도 그 사람 달력에 채워져요.',
                ),
              if (missing > 0)
                RecordNote(
                  hasAny
                      ? '$missing명은 이 달 근무가 아직 없어요.'
                      : '이 달 근무를 적은 사람이 아직 없어요.',
                ),
              if (asksForNext) _Missing(ward, month: next, today: today),
            ],
          ),
        ),
      ],
    );
  }

  /// Who put it in, and what can be done about it.
  Widget _uploaded(BuildContext context, WardRoster roster, DateTime today) {
    final at = roster.uploadedAt!;
    final name = roster.uploaderName;
    final isMine = name != null && name == ward.me.name;
    final canDelete = ward.me.isOwner || isMine;
    return Row(
      children: [
        Expanded(
          child: RecordNote(
            '${DutyWords.date(at)}에 '
            '${isMine
                ? '내가'
                : name == null
                ? '전에 있던 분이'
                : '$name님이'} 올렸어요',
            top: 0,
          ),
        ),
        if (ward.me.canUpload || canDelete)
          IconButton(
            tooltip: '${roster.month.month}월 근무표 바꾸기',
            onPressed: () => unawaited(
              WardRosterSheet.show(
                context,
                roster.month,
                canUpload: ward.me.canUpload,
                canDelete: canDelete,
              ),
            ),
            icon: Icon(
              Icons.more_horiz_rounded,
              size: 22,
              color: context.colors.icon,
            ),
          )
        else
          const SizedBox(height: 48),
      ],
    );
  }
}

/// A month nobody uploaded a roster for yet.
class _Missing extends StatelessWidget {
  const _Missing(
    this.ward, {
    required this.month,
    required this.today,
    this.isAlone = false,
  });

  final Ward ward;
  final DateTime month;
  final DateTime today;

  /// Nothing stands above it.
  final bool isAlone;

  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.only(top: isAlone ? 0 : 12),
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppUtils.keepWords(
                '${WardWords.month(month, today)} 근무표는 아직 안 올라왔어요',
              ),
              style: TextStyle(
                color: context.colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2,
                height: 1.45,
              ),
            ),
            if (!ward.me.canUpload)
              RecordNote(WardWords.whoUploads(ward), top: 0),
          ],
        ),
        if (ward.me.canUpload)
          DutyCardButton(
            icon: Icons.photo_camera_outlined,
            label: '사진으로 올리기',
            onTap: () => unawaited(uploadWardRoster(month)),
          ),
      ],
    ),
  );
}

/// Something to look into, which does not press for it.
class _Link extends StatelessWidget {
  const _Link(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: context.colors.secondaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: context.colors.muted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
