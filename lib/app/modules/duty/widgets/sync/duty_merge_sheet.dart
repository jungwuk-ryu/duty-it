import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/services/duty/duty_meeting.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Which roster to go on with, where this device and the account have
/// different ones. The calendar in it is the one each choice would leave, so
/// that nobody has to guess what a merge does.
class DutyMergeSheet extends StatefulWidget {
  const DutyMergeSheet({super.key, required this.meeting});

  final DutyMeeting meeting;

  static Future<void> show(BuildContext context) async {
    final meeting = DutySyncService.current?.meeting.value;
    if (meeting == null) return;
    await ConditionSheet.show(context, (_) => DutyMergeSheet(meeting: meeting));
  }

  @override
  State<DutyMergeSheet> createState() => _DutyMergeSheetState();
}

class _DutyMergeSheetState extends State<DutyMergeSheet> {
  final _sync = DutySyncService.current!;
  final _today = AppUtils.calendarDay(
    Get.find<DutySpaceController>().readNow(),
  );
  late final StreamSubscription<DutyMeeting?> _changes;
  late DutyMeeting _met = widget.meeting;
  late DutyMerge _choice = _met.plain;
  late DateTime _month = _firstMonth();

  @override
  void initState() {
    super.initState();
    _changes = _sync.meeting.listen((meeting) {
      if (!mounted) return;
      if (meeting != null) {
        // The other phone went on meanwhile.
        setState(() {
          _met = meeting;
          final isOffered = _choices.any((each) => each.value == _choice);
          if (!isOffered) _choice = meeting.plain;
        });
      } else if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  static DateTime _monthOf(DateTime day) => DateTime.utc(day.year, day.month);

  /// Where the two differ, from this month on if there is one.
  DateTime _firstMonth() {
    final months = {
      for (final day in [..._met.onlyHere, ..._met.onlyThere]) _monthOf(day),
    }.toList()..sort();
    final current = _monthOf(_today);
    return months.firstWhere(
      (month) => !month.isBefore(current),
      orElse: () => months.isEmpty ? current : months.last,
    );
  }

  List<AppSegment<DutyMerge>> get _choices => switch (_met) {
    _ when _met.onlyHere.isEmpty => const [
      AppSegment(value: DutyMerge.both, label: '가져오기'),
      AppSegment(value: DutyMerge.account, label: '빼고 시작하기'),
    ],
    _ when _met.isAccountEmpty => const [
      AppSegment(value: DutyMerge.phone, label: '가져오기'),
      AppSegment(value: DutyMerge.account, label: '새로 시작하기'),
    ],
    _ => const [
      AppSegment(value: DutyMerge.both, label: '합치기'),
      AppSegment(value: DutyMerge.phone, label: '이 기기 것'),
      AppSegment(value: DutyMerge.account, label: '계정 것'),
    ],
  };

  void _apply() {
    final choice = _choice;
    final done = DutySyncWords.done(_met, choice);
    unawaited(_changes.cancel());
    Navigator.of(context).pop();
    unawaited(_sync.merge(choice));
    AppUtils.showSnackBar(
      done,
      // The account hears of it only once it cannot be taken back.
      duration: DutySyncService.undoTime - const Duration(seconds: 1),
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(_sync.undoMerge());
        },
      ),
    );
  }

  /// The calendar the choice leaves, month by month.
  List<Widget> _calendar(Color color) {
    final all = _met.rosterAfter(DutyMerge.both);
    final roster = _met.rosterAfter(_choice);
    final first = all.firstDay;
    final last = all.lastDay;
    final before = DateTime.utc(_month.year, _month.month - 1);
    final after = DateTime.utc(_month.year, _month.month + 1);
    final summary = DutyMonthSummary.of(roster, _month);
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '${_month.month}월',
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '이전 달',
            onTap: first != null && _month.isAfter(_monthOf(first))
                ? () => setState(() => _month = before)
                : null,
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 달',
            onTap: last != null && _month.isBefore(_monthOf(last))
                ? () => setState(() => _month = after)
                : null,
          ),
        ],
      ),
      Semantics(
        label:
            '저장될 ${_month.month}월, '
            '근무 ${summary.workDays}일, 쉬는 날 ${summary.restDays}일',
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: DutyMonthGrid(
              month: _month,
              metrics: DutyGridMetrics.of(context, lines: 0, month: _month),
              roster: roster,
              today: _today,
              chips: const [],
              entriesOn: (_) => const [],
              onDay: (_) {},
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final outcome = DutySyncWords.outcome(_met, _choice);
    return ConditionSheet(
      title: DutySyncWords.met(_met),
      note: DutySyncWords.question(_met),
      applyLabel: '이대로 저장하기',
      onApply: _apply,
      children: [
        // Without a day of its own here, the calendar is not what it is about.
        if (_met.onlyHere.isNotEmpty) ..._calendar(colors.text),
        AppSegmentedControl<DutyMerge>(
          segments: _choices,
          selected: _choice,
          onSelected: (choice) => setState(() => _choice = choice),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            AppUtils.keepWords(outcome),
            semanticsLabel: outcome,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}
