import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/decor/widgets/day_decor_section.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_day_section.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/call_out_section.dart';
import 'package:duty_it/app/modules/duty/widgets/check_row.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_on_day.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/plans/widgets/add_plan_button.dart';
import 'package:duty_it/app/modules/wake/widgets/mission_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:duty_it/app/widgets/turning_pages.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// One day in full: its duty and the rest before it for whoever has a roster,
/// what else is on, and what was written down about it. The days beside it are
/// one tap away.
class DutyDaySheet extends StatefulWidget {
  const DutyDaySheet({super.key, required this.day});

  final DateTime day;

  static Future<void> show(BuildContext context, DateTime day) async {
    Get.find<CalendarViewController>().showDay(day);
    await Get.find<DutySpaceController>().whileOpen(
      day,
      ConditionSheet.show<void>(
        context,
        (_) => DutyDaySheet(day: day),
        // The days beside it are one tap away there, too.
        keepsPageInUse: true,
      ),
    );
  }

  @override
  State<DutyDaySheet> createState() => _DutyDaySheetState();
}

class _DutyDaySheetState extends State<DutyDaySheet> {
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  final _calendar = Get.find<CalendarViewController>();
  late DateTime _day = widget.day;

  /// How high the sheet is, and how high it stays while one steps through the
  /// days: the arrows must not move away from under the finger.
  double _height = 0;
  double _heldHeight = 0;

  /// Follows an appointment that went to another day.
  late final Worker _turns;

  @override
  void initState() {
    super.initState();
    _turns = ever(_space.openedDay, (day) {
      if (day != null && mounted) _turnTo(day);
    });
  }

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  void _go(int days) => _turnTo(DutyRoster.dayAfter(_day, days));

  void _turnTo(DateTime day) {
    if (day == _day) return;
    setState(() {
      _day = day;
      _heldHeight = _height;
    });
    _space.openedDay.value = day;
    _calendar.showDay(day);
  }

  /// Days from the epoch: they count up from page to page.
  static int _pageOf(DateTime day) => day.difference(DateTime.utc(1970)).inDays;

  void _swipe(int page) {
    HapticFeedback.selectionClick();
    _go(page - _pageOf(_day));
  }

  static String _relative(DateTime day, DateTime today) =>
      switch (day.difference(today).inDays) {
        0 => '오늘',
        1 => '내일',
        -1 => '어제',
        final days when days > 0 => '$days일 후',
        final days => '${-days}일 전',
      };

  @override
  Widget build(BuildContext context) => Obx(() {
    final today = AppUtils.calendarDay(_space.readNow());
    final shift = _store.isNurse ? _store.roster.value.shiftOn(_day) : null;
    final holiday = KoreanHolidays.nameOf(_day);
    final page = _pageOf(_day);
    final sheet = ConditionSheet(
      page: page,
      title: DutyWords.dateWithWeekday(_day),
      note: [
        _relative(_day, today),
        if (holiday != null) shift == null ? holiday : '$holiday 휴일 근무',
      ].join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '전날',
            onTap: () => _go(-1),
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 날',
            onTap: () => _go(1),
          ),
        ],
      ),
      body: TurningPages(
        page: page,
        onTurn: _swipe,
        builder: (context, each) => _DayPage(
          key: ValueKey(each),
          day: DutyRoster.dayAfter(_day, each - page),
          onFold: () => setState(() => _heldHeight = 0),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: _heldHeight),
      child: SizeReporter(onHeight: (height) => _height = height, child: sheet),
    );
  });
}

/// All there is to one day.
class _DayPage extends StatefulWidget {
  const _DayPage({super.key, required this.day, required this.onFold});

  final DateTime day;

  /// Something large opens or goes: the sheet need not stay as high as it was.
  final VoidCallback onFold;

  @override
  State<_DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<_DayPage> {
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  late final _day = widget.day;
  late final CustomCalendarController _entries = _space.openMonth(_day);
  bool _picking = false;

  @override
  void dispose() {
    _space.closeMonth(_entries);
    super.dispose();
  }

  void _pick(bool picking) {
    setState(() => _picking = picking);
    widget.onFold();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final now = _space.readNow();
    final today = AppUtils.calendarDay(now);
    // One that was kept before says nothing about somebody's days now.
    final roster = _store.isNurse ? _store.roster.value : DutyRoster.empty;
    final record = roster.dayOf(_day);
    final type = roster.typeOn(_day);
    final shift = roster.shiftOn(_day);
    final started = shift != null && !now.isBefore(shift.start);
    final more = [
      AddPlanButton(day: _day),
      DayCountRow(day: _day),
      FriendsOnDay(day: _day, now: now, roster: roster),
      DiaryDaySection(day: _day, now: now),
      DayDecorSection(day: _day),
    ];
    Widget page(List<Widget> children) => SingleChildScrollView(
      primary: false,
      padding: ConditionSheet.bodyPadding(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    if (!_store.isNurse) {
      return page([
        const SizedBox(height: 8),
        CalendarDayEntries(
          _entries,
          _day,
          onNext: (day) => _space.openedDay.value = day,
        ),
        const SizedBox(height: 4),
        ...more,
      ]);
    }
    final entries = CalendarAgenda.entrySections(_entries, _day);
    return page([
      _DutyLine(
        type: type,
        onChange: type == null ? null : () => _pick(!_picking),
        isPicking: _picking,
      ),
      AppAnimatedSize(
        child: type != null && !_picking
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: DutyBrushWrap(
                  types: roster.usable,
                  selected: type?.id,
                  canErase: type != null,
                  onSelected: (id) {
                    _store.setDuties({_day: id});
                    _pick(false);
                  },
                ),
              ),
      ),
      ..._rest(roster, shift),
      ..._alarms(now),
      if (type != null && type.kind == DutyKind.call)
        CallOutSection(
          day: _day,
          type: type,
          callOuts: record.callOuts,
          canAdd: !_day.isAfter(today),
          onChanged: (spans) => _store.setCallOuts(_day, spans),
        ),
      if (started) ..._written(record, shift),
      if (_day.isAfter(today) || record.wishedOff)
        _WishRow(
          type: type,
          wished: record.wishedOff,
          onTap: () => _store.setWishedOff(_day, !record.wishedOff),
        ),
      if (entries.isNotEmpty) ...[
        const SizedBox(height: 20),
        Divider(height: 1, color: context.colors.border),
        const SizedBox(height: 18),
        ...entries,
      ] else
        const SizedBox(height: 8),
      ...more,
    ]);
  });

  /// The rest behind the duty, or the sleep that takes the morning of a day
  /// off.
  Iterable<Widget> _rest(DutyRoster roster, DutyShift? shift) sync* {
    if (roster.isRecovery(_day)) {
      final night = roster.shiftOn(DutyRoster.dayAfter(_day, -1));
      final sleep = night == null
          ? null
          : _store.timing.value.sleepAfter(night);
      yield _Panel(
        title: '나이트 회복일',
        value: sleep == null
            ? null
            : '${DutyWords.clockOf(sleep.from)}–'
                  '${DutyWords.clockOf(sleep.to)} 수면',
        text:
            '오전은 잠으로 보내는 날이라 온전한 오프로 세지 않아요.'
            '${sleep == null ? '' : ' ${DutyWords.clockOf(sleep.to)}부터 내 시간이에요.'}',
      );
      return;
    }
    if (shift == null) return;
    final before = roster.workBefore(_day);
    if (before == null) return;
    final rest = shift.start.difference(before.end);
    final gap = roster.shortRests[_day];
    if (gap == null && rest > const Duration(hours: 72)) return;
    yield _RestPanel(
      before: before,
      shift: shift,
      rest: rest.isNegative ? Duration.zero : rest,
      gap: gap,
    );
  }

  /// What is still to ring on this day.
  Iterable<Widget> _alarms(DateTime now) sync* {
    final keeper = WakeKeeper.current;
    if (keeper == null || !keeper.isHeard) return;
    for (final alarm in keeper.plan.value.alarms) {
      if (!alarm.ringsAt.isAfter(now) ||
          !AppUtils.isSameDay(alarm.ringsAt, _day)) {
        continue;
      }
      yield Padding(
        padding: const EdgeInsets.only(top: 8),
        child: RecordLink(
          icon: alarm.isSkipped ? Icons.alarm_off_rounded : Icons.alarm_rounded,
          title: '${DutyWords.clockOf(alarm.ringsAt)} ${alarm.label}',
          note: _noteOf(alarm),
          onTap: () => unawaited(WakeSheet.show(context, alarm: alarm.key)),
        ),
      );
    }
  }

  static String _noteOf(WakeAlarm alarm) {
    if (alarm.isSkipped) return '이번만 끔';
    final hard = [?alarm.hard?.words, ?alarm.mission?.label];
    if (hard.isNotEmpty) return hard.join(' · ');
    final shift = alarm.shift;
    return switch (alarm.leavesAt) {
      _ when alarm.kind == WakeKind.afterNight =>
        '${DutyWords.clockOf(shift.end)} 퇴근',
      null => '${DutyWords.clockOf(shift.start)} 시작',
      final leave => '${DutyWords.clockOf(leave)} 출발',
    };
  }

  /// When the shift really ended, and whether there was time to eat.
  Iterable<Widget> _written(DutyDay record, DutyShift shift) sync* {
    final overtime = record.overtimeMinutes;
    yield const SizedBox(height: 14);
    yield StepperRow(
      title: '초과 근무',
      note: overtime == null
          ? null
          : overtime == 0
          ? '${DutyWords.clockOf(shift.end)}에 끝났어요'
          : '${DutyWords.clockOf(shift.end.add(Duration(minutes: overtime)))}에 끝났어요',
      value: overtime,
      words: (minutes) => switch (minutes) {
        null => '안 적음',
        0 => '정시 퇴근',
        _ => DutyWords.length(minutes),
      },
      max: 12 * 60,
      onChanged: (minutes) => _store.setOvertime(_day, minutes),
    );
    yield Row(
      children: [
        if (overtime == null)
          _TextAction(
            label: '정시에 퇴근했어요',
            onTap: () => _store.setOvertime(_day, 0),
          )
        else
          _TextAction(
            label: '초과 근무 지우기',
            onTap: () => _store.setOvertime(_day, null),
          ),
      ],
    );
    yield CheckRow(
      icon: Icons.restaurant_rounded,
      title: '식사를 못 했어요',
      isOn: record.mealSkipped,
      onTap: () => _store.setMealSkipped(_day, !record.mealSkipped),
    );
  }
}

class _DutyLine extends StatelessWidget {
  const _DutyLine({
    required this.type,
    required this.onChange,
    required this.isPicking,
  });

  final DutyType? type;
  final VoidCallback? onChange;
  final bool isPicking;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = this.type;
    return Row(
      children: [
        DutyTile(type, size: 54),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                type?.name ?? '아직 비어 있음',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.35,
                ),
              ),
              Text(
                type == null ? '이날 근무를 골라주세요' : DutyWords.about(type),
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (onChange != null)
          TextButton(
            onPressed: onChange,
            style: TextButton.styleFrom(
              backgroundColor: colors.mutedSurface,
              foregroundColor: colors.text,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(isPicking ? '닫기' : '바꾸기'),
          ),
      ],
    );
  }
}

/// A quiet box for what follows from the duties around the day.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.text,
    this.value,
    this.valueColor,
    this.chart,
  });

  final String title;
  final String? value;
  final Color? valueColor;
  final Widget? chart;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              if (value case final value?)
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor ?? colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.45,
                  ),
                ),
            ],
          ),
          if (chart case final chart?) ...[const SizedBox(height: 9), chart],
          const SizedBox(height: 6),
          Text(
            AppUtils.keepWords(text),
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _RestPanel extends StatelessWidget {
  const _RestPanel({
    required this.before,
    required this.shift,
    required this.rest,
    required this.gap,
  });

  final DutyShift before;
  final DutyShift shift;
  final Duration rest;
  final RestGap? gap;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final gap = this.gap;
    final now = Get.find<DutySpaceController>().readNow();
    final advice = gap != null
        ? DutyWords.shortfall(gap)
        : shift.start.isAfter(now)
        ? '충분히 쉴 수 있어요.'
        : '충분히 쉬었어요.';
    final color = gap == null ? duty.ok : duty.warn;
    return _Panel(
      title: '앞 근무와의 휴식',
      value: DutyWords.length(rest.inMinutes),
      valueColor: gap == null ? duty.ok : duty.warnSurfaceInk,
      chart: _RestBar(
        share: math.min(1, rest.inMinutes / (48 * 60)),
        color: color,
      ),
      text: '${DutyWords.handover(before, shift)} $advice',
    );
  }
}

/// The rest against two days, with a notch where eleven hours are.
class _RestBar extends StatelessWidget {
  const _RestBar({required this.share, required this.color});

  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 12,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: context.colors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Container(
              width: math.max(8, constraints.maxWidth * share),
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Positioned(
              left: constraints.maxWidth * 11 / 48 - 1,
              child: Container(
                width: 2,
                height: 12,
                color: context.colors.secondaryText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.link,
      padding: EdgeInsets.zero,
      minimumSize: const Size(44, 36),
      textStyle: const TextStyle(
        fontFamily: FontFamily.pretendard,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(label),
  );
}

class _WishRow extends StatelessWidget {
  const _WishRow({
    required this.type,
    required this.wished,
    required this.onTap,
  });

  final DutyType? type;
  final bool wished;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = this.type;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: CheckRow(
        icon: wished ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        title: '희망 오프',
        note: switch (type) {
          _ when !wished => '쉬고 싶은 날 표시 · 나만 보기',
          null => '근무표가 나오면 비교 · 나만 보기',
          DutyType(isOff: true) => '희망대로 오프',
          _ => '이번엔 미반영',
        },
        isOn: wished,
        onTap: onTap,
      ),
    );
  }
}
