import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/extensions/device_calendar_x.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_draft.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:duty_it/app/core/plans/plan_reminder.dart';
import 'package:duty_it/app/core/plans/plan_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/plans/plan_examples.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_summary.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_time_sheet.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_week.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What was done in the sheet, and how that is told.
enum _Deed {
  added('다시 뺐어요'),
  changed('고치기 전으로 돌렸어요'),
  removed('다시 넣었어요');

  const _Deed(this.undone);

  final String undone;
}

typedef _Outcome = ({_Deed deed, Plan plan, PlanChange change});

/// Takes an appointment down in one's own words, and shows it in its place
/// among the duties before it is put there.
class PlanSheet extends StatefulWidget {
  const PlanSheet._({required this.day, this.id});

  /// For a new one, on [day] unless the words say something else. Tells
  /// whether one was put in.
  static Future<bool> add(BuildContext context, DateTime day) =>
      _show(context, PlanSheet._(day: AppUtils.calendarDay(day)));

  /// To change the one Duit keeps as [id].
  static Future<void> edit(BuildContext context, String id) async {
    final plan = PlanBook.current?.kept.value[id];
    if (plan != null) await _show(context, PlanSheet._(day: plan.day, id: id));
  }

  final DateTime day;
  final String? id;

  static Future<bool> _show(BuildContext context, PlanSheet sheet) async {
    final outcome = await ConditionSheet.show<_Outcome>(context, (_) => sheet);
    if (outcome == null) return false;
    _tell(outcome);
    return true;
  }

  /// Brings the calendar to where it went, and says so with the way back.
  static void _tell(_Outcome outcome) {
    final (:deed, :plan, :change) = outcome;
    if (deed != _Deed.removed) {
      Get.find<CalendarViewController>().showDay(plan.day);
      final space = Get.find<DutySpaceController>();
      if (space.openedDay.value != null) space.openedDay.value = plan.day;
      if (change.isOnPhone) unawaited(space.deviceCalendar.checkAccess());
    }
    AppUtils.showSnackBar(
      [
        switch (deed) {
          _Deed.added => '${PlanWords.when(plan)}에 넣었어요',
          _Deed.changed => '일정을 고쳤어요',
          _Deed.removed => '일정을 지웠어요',
        },
        if (deed == _Deed.added && !change.isOnPhone) '듀잇에만 있어요',
        if (change.lacksReminder) '알림은 켜지 못했어요',
      ].join(' · '),
      duration: UndoWindow.time,
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(_undo(deed, change));
        },
      ),
    );
  }

  static Future<void> _undo(_Deed deed, PlanChange change) async {
    var done = deed.undone;
    try {
      await change.undo();
    } catch (error, stack) {
      // Only the phone's calendar may refuse.
      done = '되돌리지 못했어요. 휴대폰 캘린더에서 지워 주세요.';
      unawaited(reportError(error, stack));
    }
    AppUtils.showSnackBar(done);
  }

  @override
  State<PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<PlanSheet> {
  static const _margin = 20.0;

  final _book = Get.find<PlanBook>();
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();

  late final DateTime _today = AppUtils.calendarDay(_space.readNow());
  late PlanDraft _draft = switch (_book.kept.value[widget.id]) {
    final plan? => PlanDraft.of(plan, today: _today),
    null => PlanDraft.on(widget.day, today: _today),
  };
  late final _text = TextEditingController(text: _draft.text);

  /// Those the appointment and the week around it fall into.
  final _months = <DateTime, CustomCalendarController>{};

  /// Whether one that Duit keeps is to go into the phone's calendar.
  bool _moves = false;

  /// What was picked here, null for the usual one.
  PlanReminder? _reminder;
  bool _isBusy = false;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    _openMonths();
    unawaited(_book.look());
  }

  @override
  void dispose() {
    _months.values.forEach(_space.closeMonth);
    _text.dispose();
    super.dispose();
  }

  void _change(PlanDraft draft) {
    setState(() => _draft = draft);
    _openMonths();
  }

  /// A choice among chips and buttons rather than words.
  void _pick(PlanDraft draft) {
    HapticFeedback.selectionClick();
    _change(draft);
  }

  void _openMonths() {
    final plan = _draft.plan();
    final week = PlanWeek.weekOf(plan.day);
    final wanted = {
      for (final day in [week, DutyRoster.dayAfter(week, 6), plan.lastDay])
        _monthOf(day),
    };
    for (final month in wanted) {
      _months.putIfAbsent(month, () => _space.openMonth(month));
    }
    _months.removeWhere((month, controller) {
      if (wanted.contains(month)) return false;
      _space.closeMonth(controller);
      return true;
    });
  }

  static DateTime _monthOf(DateTime day) => DateTime.utc(day.year, day.month);

  // What there is around it --------------------------------------------------

  bool _isAnother(CalendarEntry entry) =>
      entry.planId == null || entry.planId != widget.id;

  List<CalendarEntry> _entriesFrom(DateTime week) {
    final last = DutyRoster.dayAfter(week, 6);
    return {
      for (final month in _months.values)
        for (final entry in month.entries)
          if (!entry.startDay.isAfter(last) &&
              !entry.endDay.isBefore(week) &&
              _isAnother(entry))
            entry.key: entry,
    }.values.toList();
  }

  /// My own appointments on [day], null where the phone's are not known and
  /// there is no other: nobody should be told a day is free that is not.
  List<OtherPlan>? _othersOn(DateTime day) {
    final month = _months[_monthOf(day)];
    if (month == null) return null;
    final found = [
      for (final entry in month.entriesOn(day))
        if (entry.type.isOwn && _isAnother(entry))
          (
            title: entry.title,
            from: _wallTime(entry, entry.startDate),
            to: _wallTime(entry, entry.endDate),
            isAllDay: entry.isAllDay,
          ),
    ];
    final data = month.data.value;
    final knowsPhone =
        Get.find<AppSettingsService>().includeDeviceEvents.value &&
        _book.access.value == CalendarAccess.allowed &&
        data != null &&
        (data.settled || data.deviceEvents.isNotEmpty);
    return found.isEmpty && !knowsPhone ? null : found;
  }

  /// The phone tells the hours of its own time zone.
  static DateTime _wallTime(CalendarEntry entry, DateTime time) =>
      entry.deviceEventId == null || entry.isAllDay
      ? time
      : time.toUtc().seoulWallTime;

  PlanFit _fit() {
    final now = _space.readNow();
    if (!_store.isNurse) return PlanFit(now: now, others: _othersOn);
    final roster = _store.roster.value;
    final friends = switch (FriendService.current) {
      final service? when service.isOffered.value => service.book.value,
      _ => null,
    };
    final together = friends == null
        ? null
        : Together(now: now, roster: roster, rosters: friends.rosters);
    return PlanFit(
      now: now,
      roster: roster,
      timing: _store.timing.value,
      offToo: (day) => [
        for (final friend
            in together?.meetingOn(day, friends!.friends).whole ?? const [])
          friend.name,
      ],
      others: _othersOn,
    );
  }

  // What is done -------------------------------------------------------------

  Future<void> _save(Plan plan, PlanReminder reminder) async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    final change = switch (widget.id) {
      null => await _book.add(plan, reminder: reminder),
      final id => await _book.change(
        id,
        plan,
        toPhone: _moves,
        reminder: reminder,
      ),
    };
    _close((
      deed: _isNew ? _Deed.added : _Deed.changed,
      plan: plan,
      change: change,
    ));
  }

  void _remove() {
    final id = widget.id;
    final plan = _book.kept.value[id];
    if (id == null || plan == null) return;
    _close((deed: _Deed.removed, plan: plan, change: _book.remove(id)));
  }

  /// Somebody may have closed the sheet while the phone was asked.
  void _close(_Outcome outcome) =>
      mounted ? Navigator.of(context).pop(outcome) : PlanSheet._tell(outcome);

  void _openDays(Plan plan) {
    final roster = _store.isNurse ? _store.roster.value : DutyRoster.empty;
    final color = DutyColors.of(context).toneOf(DutyKind.off).chart;
    final known = (roster.lastDay ?? _today).difference(_today).inDays;
    final last = DateTime.utc(_today.year + 2, _today.month, 0);
    unawaited(
      DayPickSheet.show(
        context,
        DayPickSheet(
          title: '언제예요?',
          today: _today,
          first: DateTime.utc(_today.year - 1, _today.month),
          last: plan.day.isAfter(last) ? plan.day : last,
          selected: plan.day,
          marks: {
            for (var i = 0; i <= known; i++)
              if (DutyRoster.dayAfter(_today, i) case final day
                  when roster.typeOn(day)?.isOff ?? false)
                day: (color: color, label: roster.typeOn(day)!.name),
          },
          marksNote: '점은 쉬는 날이에요',
          onPick: (day) => _pick(_draft.onDay(day)),
        ),
      ),
    );
  }

  void _openTime(Plan plan) => unawaited(
    PlanTimeSheet.show(
      context,
      PlanTimeSheet(
        plan: plan,
        onPick: (start, end) => _pick(_draft.at(start, end: end)),
      ),
    ),
  );

  // How it looks -------------------------------------------------------------

  @override
  Widget build(BuildContext context) => Obx(() {
    final fit = _fit();
    final plan = _draft.plan(collides: fit.collides);
    final notes = fit.notesOn(plan);
    final reminders = PlanReminder.of(plan, now: fit.now);
    final wanted = _reminder ?? _book.reminderFor(isAllDay: plan.isAllDay);
    final reminder = reminders.contains(wanted) ? wanted : PlanReminder.none;
    final access = _book.access.value;
    final goesToPhone = access != CalendarAccess.refused && (_isNew || _moves);
    final canSave = plan.title.isNotEmpty;
    void save() => unawaited(_save(plan, reminder));
    return ConditionSheet(
      title: _isNew ? '일정 넣기' : '일정 고치기',
      note: _isNew ? '적는 대로 날짜와 시각을 읽어요' : null,
      reachesEdges: true,
      applyLabel: '넣기',
      canApply: canSave,
      isBusy: _isBusy,
      onApply: _isNew ? save : null,
      footer: _isNew
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TwoButtons(
                quiet: '지우기',
                onQuiet: _isBusy ? null : _remove,
                main: '고치기',
                onMain: canSave && !_isBusy ? save : null,
              ),
            ),
      children: [
        _inset(
          DutyTextField(
            label: '일정',
            controller: _text,
            hint: '무슨 일정이에요?',
            maxLength: 60,
            autofocus: _isNew,
            onChanged: (text) => _change(_draft.write(text)),
            onDone: () => canSave && !notes.any((note) => note.isCareful)
                ? save()
                : FocusScope.of(context).unfocus(),
          ),
        ),
        AppAnimatedSize(child: _underField(plan)),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: PlanWeek(
            plan: plan,
            today: _today,
            roster: fit.roster,
            entries: _entriesFrom(PlanWeek.weekOf(plan.day)),
            onDay: (day) => _pick(_draft.onDay(day)),
          ),
        ),
        const SizedBox(height: 10),
        _inset(
          PlanSummary(
            plan: plan,
            today: _today,
            notes: notes,
            onOtherDay: () => _openDays(plan),
          ),
        ),
        const SizedBox(height: 4),
        _times(plan, fit),
        const SizedBox(height: 2),
        _inset(
          StepperRow(
            title: '기간',
            value: plan.nights,
            words: (nights) => PlanWords.length(nights ?? 0),
            step: 1,
            max: Plan.maxNights,
            onChanged: (nights) => _change(_draft.lasting(nights)),
          ),
        ),
        AppAnimatedSize(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (access == CalendarAccess.allowed) ?_places(),
              if (access != null && goesToPhone && reminders.length > 1)
                _Line(
                  title: '알림',
                  children: [
                    for (final each in reminders)
                      ChoiceTag(
                        label: each.label,
                        isOn: each == reminder,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _book.pickReminder(each, isAllDay: plan.isAllDay);
                          setState(() => _reminder = each);
                        },
                      ),
                  ],
                ),
              if (access != null)
                _inset(_Whereabouts(access, goesToPhone: goesToPhone)),
            ],
          ),
        ),
      ],
    );
  });

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _margin),
    child: child,
  );

  /// How to write it as long as there is nothing, then what is missing or not
  /// done the way it was meant.
  Widget _underField(Plan plan) {
    final note = plan.title.isEmpty
        ? '무슨 일정인지도 적어 주세요'
        : _draft.repeats
        ? '한 번만 넣어요. 반복은 휴대폰 캘린더에서 정할 수 있어요.'
        : null;
    if (_draft.text.trim().isNotEmpty) {
      return note == null
          ? const SizedBox(width: double.infinity)
          : _inset(RecordNote(note, top: 8));
    }
    return ChoiceRow(
      label: '이렇게 적어도 돼요',
      margin: _margin,
      children: [
        for (final example in planExamples(
          today: _today,
          opened: widget.day,
          roster: _store.isNurse ? _store.roster.value : null,
        ))
          ChoiceTag(
            label: example,
            isOn: false,
            onTap: () {
              _text.value = TextEditingValue(
                text: example,
                selection: TextSelection.collapsed(offset: example.length),
              );
              _pick(_draft.write(example));
            },
          ),
      ],
    );
  }

  Widget _times(Plan plan, PlanFit fit) {
    final Plan(:start) = plan;
    final times = [
      ...fit.timesOn(plan.day),
      if (start != null &&
          !fit.timesOn(plan.day).any((time) => time.minute == start))
        (label: null, minute: start),
    ]..sort((a, b) => a.minute.compareTo(b.minute));
    return ChoiceRow(
      label: '시각',
      margin: _margin,
      children: [
        ChoiceTag(
          label: '종일',
          isOn: plan.isAllDay,
          onTap: () => _pick(_draft.at(null)),
        ),
        for (final (:label, :minute) in times) ...[
          ChoiceTag(
            label: [?label, DutyWords.clock(minute)].join(' '),
            isOn: minute == start,
            onTap: () => _pick(_draft.at(minute)),
          ),
          // ‘7시’ may be in the morning as well.
          if (minute == start && _draft.otherHalf != null)
            ChoiceTag(
              label: '아니면 ${DutyWords.clock(minute + 12 * 60)}',
              isOn: false,
              onTap: () => _pick(_draft.at((minute + 12 * 60) % (24 * 60))),
            ),
        ],
        ChoiceTag(
          label: '다른 시각',
          leading: const Icon(Icons.schedule_rounded),
          isOn: false,
          onTap: () => _openTime(plan),
        ),
      ],
    );
  }

  /// The phone's calendars where there is a choice.
  Widget? _places() {
    final calendars = _book.calendars.value;
    if (calendars.isEmpty || _isNew && calendars.length == 1) return null;
    return _Line(
      title: '캘린더',
      children: [
        if (!_isNew)
          ChoiceTag(
            label: '듀잇에만',
            isOn: !_moves,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _moves = false);
            },
          ),
        for (final calendar in calendars)
          ChoiceTag(
            label: calendar.name,
            leading: _Dot(calendar.color),
            isOn: (_isNew || _moves) && calendar.id == _book.calendar?.id,
            onTap: () {
              HapticFeedback.selectionClick();
              _book.pickCalendar(calendar.id);
              setState(() => _moves = true);
            },
          ),
      ],
    );
  }
}

/// Choices beside what they are for. More of them come in from the side.
class _Line extends StatelessWidget {
  const _Line({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: _PlanSheetState._margin),
        child: ExcludeSemantics(
          child: Text(
            title,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
      ),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: ChoiceRow(
            label: title,
            margin: _PlanSheetState._margin,
            children: children,
          ),
        ),
      ),
    ],
  );
}

/// Stands for one of the phone's calendars.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 10,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? context.colors.muted,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// Who gets to see it, before it is anywhere.
class _Whereabouts extends StatelessWidget {
  const _Whereabouts(this.access, {required this.goesToPhone});

  final CalendarAccess access;
  final bool goesToPhone;

  @override
  Widget build(BuildContext context) {
    final book = Get.find<PlanBook>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RecordNote(switch (access) {
          CalendarAccess.unasked when goesToPhone =>
            '휴대폰 캘린더에 넣어도 되는지 한 번 물어봐요. '
                '허락하지 않으면 듀잇에만 남아요.',
          CalendarAccess.allowed when goesToPhone =>
            '${book.calendars.value.isEmpty ? '휴대폰에 ‘듀잇’ 캘린더를 만들어 넣어요' : '휴대폰 캘린더에 들어가서 다른 캘린더 앱에서도 보여요'}. '
                '친구에게는 보이지 않아요.',
          _ => '듀잇에만 남아요. 앱을 지우면 함께 사라져요.',
        }, top: 6),
        if (access == CalendarAccess.refused)
          TextButton(
            onPressed: () => unawaited(book.allow()),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.link,
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 40),
            ),
            child: const Text('휴대폰 캘린더에도 넣기'),
          ),
      ],
    );
  }
}
