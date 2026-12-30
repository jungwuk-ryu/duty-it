import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_news.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_notices.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/device_calendar_switch.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/duty/phone_look.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What the duty space is doing: which day is open, and the brush while the
/// roster is painted. What the roster holds is the [DutyStore]'s.
class DutySpaceController extends GetxController {
  DutySpaceController({
    this._clock = DateTime.now,
    this._memory = const SignMemory(),
  });

  final DateTime Function() _clock;
  final SignMemory _memory;
  final DutyStore _store = Get.find<DutyStore>();

  /// Now by Korea's wall clock, which rosters are written in.
  DateTime readNow() => _clock().toUtc().seoulWallTime;

  /// The day whose sheet is open, ringed in the month.
  final openedDay = Rxn<DateTime>();
  int _daySheets = 0;

  /// Rings [day] until the [sheet] about it is closed.
  Future<void> whileOpen(DateTime day, Future<void> sheet) async {
    final number = ++_daySheets;
    openedDay.value = day;
    await sheet;
    // Another day may have been opened in its place by then.
    if (number == _daySheets) openedDay.value = null;
  }

  /// A day asked for from outside, such as from a home-screen widget. The
  /// calendar opens it as soon as it is up.
  final requestedDay = Rxn<DateTime>();

  /// A roster that is nobody's, for as long as it is shown what one is good
  /// for.
  final sample = Rxn<DutyRoster>();

  /// What the calendar shows. All there is to do is done to the one in the
  /// [DutyStore].
  DutyRoster get shownRoster => sample.value ?? _store.roster.value;

  /// Whether the phone's own appointments are in the month.
  final deviceCalendar = DeviceCalendarSwitch();

  /// The card with the next duty has scrolled out of sight, so that the bar on
  /// top tells it instead.
  final isCardAway = false.obs;

  /// Brings the page back to its top.
  VoidCallback? scrollToTop;

  /// Finds the card with the next duty, null where it is not on the screen.
  SkyPlace? Function()? findCard;

  final friends = FriendsLook();

  // ---------- Records ----------

  /// The records are on a whole year rather than a month.
  final isYearly = false.obs;

  /// A month's duties are held against the month before, rather than against
  /// how many there usually are.
  final comparesPrevious = false.obs;

  /// The row of the month that names its days.
  final pickedCount = Rxn<DutyCount>();

  /// Amounts of money are covered until asked for: phones lie on the desk of
  /// the ward.
  final showsPay = false.obs;

  /// What stands out on the map of the year.
  final yearFocus = YearFocus.everything.obs;

  /// Access to the phone's calendar may be taken back in the system settings.
  late final AppLifecycleListener _lifecycle;

  @override
  void onInit() {
    super.onInit();
    _lifecycle = AppLifecycleListener(onResume: deviceCalendar.checkAccess);
    _rosterChanges = _store.roster.listen((_) => _compareAgain());
    DutySyncService.current?.onNews = showDutySyncNews;
    CandidacyBook.current?.onNews = CandidacyActions.tellNews;
    DiaryVault.current?.onNews = showDiaryNews;
  }

  @override
  void onReady() {
    super.onReady();
    // Once every service is there, unless it is over already.
    if (!isClosed) unawaited(deviceCalendar.checkAccess());
  }

  // ---------- Painting ----------

  final isPainting = false.obs;

  /// The duty the brush puts down; null rubs out.
  final brush = RxnString('D');

  /// What each stroke changed, the last one last.
  final _strokes = <Map<DateTime, String?>>[].obs;
  Map<DateTime, String?>? _stroke;

  /// The days the finger has passed over in this stroke, on its way to where
  /// it is.
  final _sweep = <DateTime>[];

  /// More than anyone takes back one at a time.
  static const _maxStrokes = 60;

  bool get canUndo => _strokes.isNotEmpty;

  void startPainting({String? brush}) {
    final usable = _store.roster.value.usable;
    if (brush != null) this.brush.value = brush;
    // The duty it last held may be gone from the list.
    final held = this.brush.value;
    if (held != null && !usable.any((type) => type.id == held)) {
      this.brush.value = usable.first.id;
    }
    if (isPainting.value) return;
    _strokes.clear();
    isPainting.value = true;
  }

  void stopPainting() {
    endStroke();
    isPainting.value = false;
    _strokes.clear();
  }

  /// One day touched on its own. The same duty again takes it back off.
  void paintDay(DateTime day) {
    final had = _store.roster.value.dayOf(day).typeId;
    _put(day, had == brush.value ? null : brush.value);
    endStroke();
  }

  /// A day the finger passes over. Everything until [endStroke] is taken back
  /// at once. A finger that goes back the way it came has thought better of
  /// it: what lies behind it then is as it was before.
  void sweepOver(DateTime day) {
    final at = _sweep.indexOf(day);
    if (at == -1) {
      _sweep.add(day);
      _put(day, brush.value);
    } else {
      _leave(_sweep.sublist(at + 1));
      _sweep.length = at + 1;
    }
  }

  void _leave(List<DateTime> days) {
    final stroke = _stroke;
    if (stroke == null) return;
    final changed = days.where(stroke.containsKey).toList();
    if (changed.isEmpty) return;
    HapticFeedback.selectionClick();
    _store.setDuties({for (final day in changed) day: stroke.remove(day)});
  }

  void _put(DateTime day, String? typeId) {
    final before = _store.setDuties({day: typeId});
    if (before.isEmpty) return;
    HapticFeedback.selectionClick();
    final stroke = _stroke ??= {};
    for (final MapEntry(:key, :value) in before.entries) {
      stroke.putIfAbsent(key, () => value);
    }
  }

  void endStroke() {
    final stroke = _stroke;
    _stroke = null;
    _sweep.clear();
    if (stroke == null || stroke.isEmpty) return;
    _strokes.add(stroke);
    if (_strokes.length > _maxStrokes) _strokes.removeAt(0);
  }

  void undo() {
    endStroke();
    if (_strokes.isEmpty) return;
    HapticFeedback.selectionClick();
    _store.setDuties(_strokes.removeLast());
  }

  // ---------- Months ----------

  /// The events, postings and appointments of the months in use, loaded once
  /// however many places show them.
  final _months = <DateTime, _OpenMonth>{};
  late final StreamSubscription<DutyRoster> _rosterChanges;

  /// What titles in the phone's calendar stand for, by what was said when the
  /// roster was brought in from there. Null until there is something to look
  /// at.
  KnownSigns? _signs;

  /// Which of the phone's calendars can only be read, as far as they were
  /// asked about.
  final _readOnly = <String, bool>{};

  /// Counts up when [lookAt] may see something else in the same events.
  final looks = 0.obs;

  /// Tells the duties among [events] of the phone's calendar from the
  /// appointments.
  PhoneLook lookAt(List<dcp.Event> events) {
    if (events.isEmpty) return const PhoneLook();
    if (_signs == null) {
      _signs = const KnownSigns();
      unawaited(recallSigns());
    }
    final calendars = {for (final event in events) event.calendarId};
    if (!calendars.every(_readOnly.containsKey)) {
      unawaited(_learnCalendars(calendars));
    }
    return PhoneLook.at(
      events,
      roster: _store.roster.value,
      known: _signs!,
      readOnly: {
        for (final MapEntry(key: id, value: isReadOnly) in _readOnly.entries)
          if (isReadOnly) id,
      },
      outings: PlanBook.current?.outings ?? const {},
    );
  }

  Future<void> _learnCalendars(Set<String> ids) async {
    // One the phone does not tell of is not asked about again.
    for (final id in ids) {
      _readOnly.putIfAbsent(id, () => false);
    }
    try {
      for (final calendar in await Get.find<CalendarService>().getCalendars()) {
        _readOnly[calendar.id] = calendar.readOnly;
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (!isClosed) _compareAgain();
  }

  /// Reads again what the titles stand for.
  Future<void> recallSigns() async {
    _signs = await _memory.recall();
    if (!isClosed) _compareAgain();
  }

  void _compareAgain() {
    looks.value++;
    for (final open in _months.values) {
      open.controller.compareAgain();
    }
  }

  CustomCalendarController openMonth(DateTime month) {
    final open = _months.putIfAbsent(
      DateTime(month.year, month.month),
      () => _OpenMonth(
        CustomCalendarController(
          DateTime(month.year, month.month),
          lookAt: lookAt,
        )..init(),
      ),
    );
    open.users++;
    return open.controller;
  }

  void closeMonth(CustomCalendarController controller) {
    final open = _months[controller.calendarMonth];
    if (open == null || open.controller != controller) return;
    if (--open.users > 0) return;
    _months.remove(controller.calendarMonth);
    controller.dispose();
  }

  @override
  void onClose() {
    DutySyncService.current?.onNews = null;
    CandidacyBook.current?.onNews = null;
    DiaryVault.current?.onNews = null;
    _lifecycle.dispose();
    unawaited(_rosterChanges.cancel());
    deviceCalendar.close();
    for (final open in _months.values) {
      open.controller.dispose();
    }
    _months.clear();
    super.onClose();
  }
}

class _OpenMonth {
  _OpenMonth(this.controller);

  final CustomCalendarController controller;
  int users = 0;
}
