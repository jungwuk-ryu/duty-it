import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/random_id.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// The duty roster on this phone. Every screen reads it here, and every edit
/// goes through here: it is saved and shown at once, with or without an
/// account.
class DutyStore extends GetxService {
  DutyStore({LocalBox? box, this._now = DateTime.now})
    : _box = box ?? LocalBox(DutyRecords.boxName);

  static DutyStore? get current =>
      Get.isRegistered<DutyStore>() ? Get.find<DutyStore>() : null;

  /// The same, for what is there before the first one and outlives the last.
  static final latest = ValueNotifier<DutyStore?>(null);

  final LocalBox _box;
  final DateTime Function() _now;

  /// What the account hears about, and how far it has.
  late final records = DutyRecords(_box, now: _now);

  /// Goes up with every change of the records, for whoever reads those that
  /// make no roster.
  final revision = 0.obs;

  final roster = DutyRoster.empty.obs;
  final settings = const DutySpaceSettings().obs;

  bool get isNurse => settings.value.role == DutyRole.nurse;

  bool get hasDuties => roster.value.firstDay != null;

  final timing = const DutyTiming().obs;
  final wake = const WakeSettings().obs;

  /// What holds for the alarms of one duty just once, by its day.
  final wakeDays = <DateTime, WakeDay>{}.obs;

  /// The day to ask for days off by, by the first of its month.
  final wishDeadlines = <DateTime, DateTime>{}.obs;

  /// Stays on this phone, as does everything about pay.
  final wage = const DutyWage().obs;

  /// How many days off the hospital gives each month; null for as many as
  /// there are Saturdays, Sundays and holidays.
  final monthlyOffDays = Rxn<int>();

  /// The day of the month the pay period starts on.
  final payPeriodStart = 1.obs;

  /// The card on top of the roster takes one line. It never unfolds by itself.
  final cardFolded = true.obs;

  /// How many lines of names each week has under its duties; none leaves dots.
  final nameLines = 1.obs;

  /// The line that tells about the roster was sent away.
  final hidesInvitation = false.obs;

  /// The line that offers the phone's calendar was sent away.
  final hidesPhoneOffer = false.obs;

  /// The year a student was last asked whether they have a hospital by now.
  final askedStudentIn = 0.obs;

  /// What was set up here, and what is still offered.
  final setup = const DutySetup().obs;

  /// Which of the phone's calendars says what the roster says, null for none,
  /// and how it says it.
  final phoneCalendarId = Rxn<String>();
  final entryStyle = const DutyEntryStyle().obs;

  static const _wageKey = 'local/wage';
  static const _monthlyOffDaysKey = 'local/monthlyOffDays';
  static const _payPeriodStartKey = 'local/payPeriodStart';
  static const _cardFoldedKey = 'local/cardFolded';
  static const _nameLinesKey = 'local/nameLines';
  static const _hidesInvitationKey = 'local/hidesInvitation';
  static const _hidesPhoneOfferKey = 'local/hidesPhoneOffer';
  static const _phoneOfferDaysKey = 'local/phoneOfferDays';
  static const _guidedKey = 'local/guided';
  static const _askedStudentKey = 'local/askedStudent';
  static const _setupKey = 'local/setup';
  static const _phoneCalendarKey = 'local/phoneCalendar';
  static const _entryStyleKey = 'local/entryStyle';
  static const _payslipPrefix = 'local/payslip/';

  @override
  void onClose() {
    if (latest.value == this) latest.value = null;
    super.onClose();
  }

  @override
  void onInit() {
    super.onInit();
    latest.value = this;
    refreshFromRecords();
    if (_box.read<Map<String, dynamic>>(_wageKey) case final saved?) {
      wage.value = DutyWage.fromValue(saved);
    }
    monthlyOffDays.value = _box.read<int>(_monthlyOffDaysKey);
    payPeriodStart.value = _box.read<int>(_payPeriodStartKey) ?? 1;
    cardFolded.value = _box.read<bool>(_cardFoldedKey) ?? true;
    nameLines.value = _box.read<int>(_nameLinesKey) ?? 1;
    // Somebody whose roster could not be read this time has one already.
    hidesInvitation.value =
        !isReadable || (_box.read<bool>(_hidesInvitationKey) ?? false);
    hidesPhoneOffer.value =
        !isReadable ||
        (_box.read<bool>(_hidesPhoneOfferKey) ?? false) ||
        _phoneOfferDays.length >= phoneOfferLasts;
    askedStudentIn.value = _box.read<int>(_askedStudentKey) ?? 0;
    setup.value = DutySetup.fromValue(
      _box.read<Map<String, dynamic>>(_setupKey) ?? const {},
    );
    phoneCalendarId.value = _box.read<String>(_phoneCalendarKey);
    entryStyle.value = DutyEntryStyle.fromValue(
      _box.read<Map<String, dynamic>>(_entryStyleKey) ?? const {},
    );
  }

  /// Whether what is on this device could be read when the app started.
  bool get isReadable => _box.isAvailable;

  /// Shows what the records hold, after an edit or news from the account.
  void refreshFromRecords() {
    roster.value = DutyRoster.fromValues(
      types: records.valuesOf(DutyCollection.types),
      days: records.valuesOf(DutyCollection.days),
    );
    settings.value = DutySpaceSettings.fromValue(
      _only(DutyCollection.settings) ?? const {},
    );
    final alarms = _only(DutyCollection.alarms) ?? const {};
    timing.value = DutyTiming.fromValue(alarms);
    wake.value = WakeSettings.fromValue(alarms);
    wakeDays.value = {
      for (final MapEntry(:key, :value)
          in records.valuesOf(DutyCollection.wakeDays).entries)
        ?AppUtils.parseIsoDate(key): WakeDay.fromValue(value),
    };
    wishDeadlines.value = {
      for (final MapEntry(key: month, :value)
          in records.valuesOf(DutyCollection.months).entries)
        if (value['wishDeadline'] case final String deadline)
          ?AppUtils.parseIsoDate('$month-01'): ?AppUtils.parseIsoDate(deadline),
    };
    revision.value++;
  }

  Map<String, dynamic>? _only(DutyCollection collection) =>
      records.find(collection, DutyRecords.onlyKey)?.value;

  static String _key(DateTime day) => AppUtils.formatIsoDate(day);

  /// The records changed: show them and put them on disk.
  void _changed() {
    refreshFromRecords();
    unawaited(records.save().catchError((_) {}));
    onEdit?.call();
  }

  /// Hears of every edit made here, to pass it on to the account.
  void Function()? onEdit;

  /// Makes one edit of the records that make no roster. [change] says whether
  /// there is anything new to show and to pass on.
  void edit(bool Function(DutyRecords records) change) {
    if (change(records)) _changed();
  }

  /// Where whoever makes those edits keeps what goes along with them on this
  /// phone, under keys of its own that start with `local/`.
  LocalBox get box => _box;

  /// Puts a duty on each day, or takes it away where its id is null, as one
  /// change. Returns what the days had before, to put back with the same call.
  Map<DateTime, String?> setDuties(Map<DateTime, String?> duties) {
    final before = <DateTime, String?>{};
    for (final MapEntry(key: day, value: id) in duties.entries) {
      final was = roster.value.dayOf(day).typeId;
      if (_editDay(day, {'typeId': id})) before[day] = was;
    }
    if (before.isNotEmpty) _changed();
    return before;
  }

  /// Puts whole days back as they were; null is an empty one.
  void putBackDays(Map<DateTime, Map<String, dynamic>?> days) {
    var changed = false;
    for (final MapEntry(key: day, :value) in days.entries) {
      changed |= _editDay(day, value ?? DutyDay.empty.toValue());
    }
    if (changed) _changed();
  }

  bool _editDay(DateTime day, Map<String, dynamic> fields) {
    final key = _key(day);
    Object? duty() => records.find(DutyCollection.days, key)?.value?['typeId'];
    final before = duty();
    final isChanged = records.edit(
      DutyCollection.days,
      key,
      fields,
      initial: DutyDay.empty.toValue(),
    );
    // An alarm was turned off for the duty there was. Were that to go for the
    // one there is now, somebody would sleep through it.
    if (duty() != before && wakeDays[day] != null) {
      records.edit(
        DutyCollection.wakeDays,
        key,
        WakeDay.none.toValue(),
        initial: WakeDay.none.toValue(),
      );
    }
    return isChanged;
  }

  void _setDay(DateTime day, Map<String, dynamic> fields) {
    if (_editDay(day, fields)) _changed();
  }

  /// Null takes back what was written down; 0 is having left on time.
  void setOvertime(DateTime day, int? minutes) =>
      _setDay(day, {'overtimeMinutes': minutes?.clamp(0, 24 * 60)});

  void setMealSkipped(DateTime day, bool skipped) =>
      _setDay(day, {'mealSkipped': skipped});

  void setWishedOff(DateTime day, bool wished) =>
      _setDay(day, {'wishedOff': wished});

  void setCallOuts(DateTime day, List<CallOut> callOuts) => _setDay(day, {
    'callOuts': DutyDay.callOutsValue(
      [...callOuts]..sort((a, b) => a.start.compareTo(b.start)),
    ),
  });

  void setWishDeadline(DateTime month, DateTime? deadline) {
    final key = _key(month).substring(0, 7);
    if (records.edit(
      DutyCollection.months,
      key,
      {'wishDeadline': deadline == null ? null : _key(deadline)},
      initial: const {'wishDeadline': null},
    )) {
      _changed();
    }
  }

  /// An id for a duty of one's own. The letter would not do: two phones could
  /// each make a different duty with the same one.
  String newTypeId() {
    var id = randomId(8);
    while (roster.value.types.containsKey(id)) {
      id = randomId(8);
    }
    return id;
  }

  /// Adds a duty, or changes the one with its id. Every day that has it goes
  /// along.
  void saveType(DutyType type) {
    final before = roster.value.types[type.id];
    if (before == null) {
      final last = roster.value.types.values.fold(
        0,
        (highest, type) => max(highest, type.sortOrder),
      );
      records.create(DutyCollection.types, type.id, {
        ...type.toValue(),
        'sortOrder': last + 1,
      });
    } else if (!records.edit(
      DutyCollection.types,
      type.id,
      type.toValue(),
      initial: before.toValue(),
    )) {
      return;
    }
    _changed();
  }

  /// Takes a duty off the list for good, and off the days that have it: they
  /// would be left with a letter nobody knows. What everyone starts with
  /// stays.
  void deleteType(String id) {
    if (DutyType.builtInById.containsKey(id)) return;
    for (final MapEntry(key: day, :value) in roster.value.days.entries) {
      if (value.typeId == id) _editDay(day, const {'typeId': null});
    }
    records.delete(DutyCollection.types, id);
    _changed();
  }

  void saveSettings(DutySpaceSettings next) {
    if (records.edit(
      DutyCollection.settings,
      DutyRecords.onlyKey,
      next.toValue(),
      initial: const DutySpaceSettings().toValue(),
    )) {
      _changed();
    }
  }

  /// The way to work and the time to get ready. All of it is kept even where
  /// it is what we suggested: the person has looked at it.
  void saveTiming({
    required int commuteMinutes,
    required int prepareMinutes,
    required int earlyMinutes,
  }) => _saveAlarms({
    'commuteMinutes': commuteMinutes,
    'prepareMinutes': prepareMinutes,
    'earlyMinutes': earlyMinutes,
  });

  void saveTimes(DutyTiming next) =>
      _saveChanged(timing.value.toValue(), next.toValue());

  void saveWake(WakeSettings next) =>
      _saveChanged(wake.value.toValue(), next.toValue());

  /// What stays as it is on this phone may be otherwise in the account.
  void _saveChanged(Map<String, dynamic> before, Map<String, dynamic> next) =>
      _saveAlarms({
        for (final MapEntry(:key, :value) in next.entries)
          if (before[key] != value) key: value,
      });

  void _saveAlarms(Map<String, dynamic> value) {
    if (value.isEmpty) return;
    if (_only(DutyCollection.alarms) == null) {
      // The account may have the rest of it from another phone.
      records.create(
        DutyCollection.alarms,
        DutyRecords.onlyKey,
        value,
        chosen: {...value.keys},
      );
    } else if (!records.edit(
      DutyCollection.alarms,
      DutyRecords.onlyKey,
      value,
      initial: const {},
    )) {
      return;
    }
    _changed();
  }

  /// Turns one alarm of the duty on [day] off just this once, or on again.
  void setAlarmSkipped(DateTime day, WakeKind kind, bool isSkipped) {
    if (records.edit(DutyCollection.wakeDays, _key(day), {
      switch (kind) {
        WakeKind.wake => 'skipsWake',
        WakeKind.nap => 'skipsNap',
        WakeKind.afterNight => 'skipsAfterNight',
      }: isSkipped,
    }, initial: WakeDay.none.toValue())) {
      _changed();
    }
  }

  /// Whether turning off the alarm of the duty on [day] takes a mission just
  /// this once, or null for as it is on other days.
  void setAlarmMission(DateTime day, bool? usesMission) {
    if (records.edit(DutyCollection.wakeDays, _key(day), {
      'usesMission': usesMission,
    }, initial: WakeDay.none.toValue())) {
      _changed();
    }
  }

  void saveWage(DutyWage next) {
    wage.value = next;
    _keep(_wageKey, next.toValue());
  }

  void saveMonthlyOffDays(int? days) {
    monthlyOffDays.value = days;
    _keep(_monthlyOffDaysKey, days);
  }

  void savePayPeriodStart(int day) {
    payPeriodStart.value = day;
    _keep(_payPeriodStartKey, day);
  }

  /// What was typed off the payslip of [month], by the name of each line.
  Map<String, String> payslipOf(DateTime month) => {
    for (final MapEntry(:key, :value)
        in (_box.read<Map<String, dynamic>>(_payslipKey(month)) ?? const {})
            .entries)
      if (value is String) key: value,
  };

  void savePayslip(DateTime month, Map<String, String> typed) {
    if (mapEquals(typed, payslipOf(month))) return;
    final key = _payslipKey(month);
    if (typed.isEmpty) {
      if (_box.hasData(key)) unawaited(_box.remove(key).catchError((_) {}));
      return;
    }
    _keep(key, typed);
  }

  static String _payslipKey(DateTime month) =>
      '$_payslipPrefix${_key(month).substring(0, 7)}';

  void saveCardFolded(bool folded) {
    cardFolded.value = folded;
    _keep(_cardFoldedKey, folded);
  }

  /// Somebody came for what the card says. Next time it is again as they left
  /// it.
  void unfoldCard() => cardFolded.value = false;

  void saveNameLines(int lines) {
    nameLines.value = lines;
    _keep(_nameLinesKey, lines);
  }

  void hideInvitation() {
    hidesInvitation.value = true;
    _keep(_hidesInvitationKey, true);
  }

  void hidePhoneOffer() {
    hidesPhoneOffer.value = true;
    _keep(_hidesPhoneOfferKey, true);
  }

  /// On how many days the phone's calendar is offered to somebody who says
  /// nothing to it. That is an answer too.
  static const phoneOfferLasts = 3;

  List<String> get _phoneOfferDays => [
    ...?_box.read<List<dynamic>>(_phoneOfferDaysKey)?.whereType<String>(),
  ];

  /// Somebody had the offer before them on [day]. It stays for as long as the
  /// app is open, and is gone the next time once that were enough.
  void notePhoneOffer(DateTime day) {
    final days = _phoneOfferDays;
    final key = _key(day);
    if (!days.contains(key)) _keep(_phoneOfferDaysKey, [...days, key]);
  }

  /// The guide through the calendar was here once.
  bool get wasGuided => !isReadable || (_box.read<bool>(_guidedKey) ?? false);
  void noteGuided() => _keep(_guidedKey, true);

  void noteAskedStudent(int year) {
    askedStudentIn.value = year;
    _keep(_askedStudentKey, year);
  }

  void saveSetup(DutySetup next) {
    setup.value = next;
    _keep(_setupKey, next.toValue());
  }

  void savePhoneCalendar(String? calendarId) {
    phoneCalendarId.value = calendarId;
    _keep(_phoneCalendarKey, calendarId);
  }

  void saveEntryStyle(DutyEntryStyle next) {
    entryStyle.value = next;
    _keep(_entryStyleKey, next.toValue());
  }

  void _keep(String key, Object? value) =>
      unawaited(_box.write(key, value).catchError((_) {}));
}
