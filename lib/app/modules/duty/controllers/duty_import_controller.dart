import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/phone_notes.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// How far somebody is on the way from the calendar they used until now into
/// the roster.
enum ImportStep {
  /// How it goes, and which pictures to take.
  start,
  reading,

  /// Looking in the phone's calendar instead.
  phone,

  /// Whose duties are meant, where the phone has those of several people.
  person,

  /// The signs only the person can explain.
  questions,

  /// The months as they will be.
  check,
}

/// Brings in duties from pictures of another calendar, or from the phone's.
/// Nothing goes into the roster before the person has seen it and says so.
class DutyImportController extends GetxController {
  DutyImportController({
    ImportVisit? visit,
    this._picker = const PicturePicker(),
    CaptureService? captures,
    this._phone = const PhoneNotes(),
    this._memory = const SignMemory(),
    this._openSettings = openAppSettings,
  }) : visit = visit ?? ImportVisit(),
       _captures = captures ?? CaptureService();

  final ImportVisit visit;
  final PicturePicker _picker;
  final CaptureService _captures;
  final PhoneNotes _phone;
  final SignMemory _memory;
  final Future<bool> Function() _openSettings;

  final DutyStore _store = Get.find<DutyStore>();
  final DutySpaceController _space = Get.find<DutySpaceController>();

  DateTime get today => AppUtils.calendarDay(_space.readNow());

  /// This month, by its first day.
  DateTime get currentMonth => DateTime.utc(today.year, today.month);

  late final step = _firstStep.obs;

  ImportStep get _firstStep =>
      visit.isForPhone ? ImportStep.phone : ImportStep.start;

  /// Whether going back leaves the page.
  bool get isFirstStep => step.value == _firstStep;

  /// Why the last pictures, or the phone's calendar, led nowhere.
  final problem = RxnString();

  @override
  void onInit() {
    super.onInit();
    _returns = AppLifecycleListener(onResume: () => unawaited(_lookAgain()));
    if (visit.resumed case (:final import, :final pictures)?) {
      this.pictures.value = pictures;
      _hold(import);
    } else if (visit.isForPhone) {
      unawaited(_lookAgain());
    }
  }

  @override
  void onClose() {
    _run++;
    _returns.dispose();
    if (visit.left == null) _dropPictures();
    super.onClose();
  }

  /// One step back. False where there is none left, on the first.
  bool back() {
    if (isFirstStep) return false;
    switch (step.value) {
      case ImportStep.reading:
        _run++;
        _dropPictures();
        step.value = ImportStep.start;
      case ImportStep.start || ImportStep.phone:
        _goTo(_firstStep);
      case ImportStep.person:
        step.value = ImportStep.phone;
      case ImportStep.check when import!.questions.isNotEmpty:
        step.value = ImportStep.questions;
      case ImportStep.questions || ImportStep.check:
        step.value = !import!.isFromPhone
            ? ImportStep.start
            : people.length > 1
            ? ImportStep.person
            : ImportStep.phone;
    }
    return true;
  }

  /// What the back button does.
  void leaveStep() {
    if (!back()) AppUtils.back();
  }

  /// Changes over to pictures, or to the phone's calendar.
  void _goTo(ImportStep source) {
    problem.value = null;
    step.value = source;
  }

  void usePictures() => _goTo(ImportStep.start);

  void usePhone() {
    _goTo(ImportStep.phone);
    unawaited(_lookAgain());
  }

  // ---------- Reading ----------

  final pictures = <ImportPicture>[].obs;

  /// The picture on screen while they are read.
  final shown = 0.obs;

  /// Whether that one shows what was read on it.
  final isRevealed = false.obs;

  bool _isPicking = false;

  /// Counts up to stop the reading that is under way.
  int _run = 0;

  /// How long a picture is seen before it shows what was read.
  static const _glance = Duration(milliseconds: 320);

  /// How long it then stays. With many pictures each gets a little less.
  Duration get _look => Duration(
    milliseconds: math.min(1250, 7000 ~/ math.max(1, pictures.length)),
  );

  /// How long it takes for all that was read to show.
  Duration get revealTime => _look * .68;

  Future<void> pick() async {
    if (_isPicking) return;
    _isPicking = true;
    final List<PictureLoader> picked;
    try {
      picked = await _picker.pick();
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (!isClosed) problem.value = '사진첩을 열지 못했어요. 잠시 뒤에 다시 해주세요';
      return;
    } finally {
      _isPicking = false;
    }
    if (!isClosed && picked.isNotEmpty) await _read(picked);
  }

  Future<void> _read(List<PictureLoader> loaders) async {
    final run = ++_run;
    bool isOver() => isClosed || run != _run;
    _dropPictures();
    _import.value = visit.left = null;
    problem.value = null;
    final own = [for (final _ in loaders) ImportPicture()];
    pictures.value = own;
    shown.value = 0;
    isRevealed.value = false;
    step.value = ImportStep.reading;

    final types = _store.roster.value.usable;
    final meanings = meaningsOf(types);
    final remembered = _memory.recall();
    Future<void> read(int index) async {
      final picture = own[index];
      try {
        final encoded = await loaders[index]();
        if (encoded == null || isOver()) return;
        final image = await _captures.open(encoded);
        if (isOver()) return image.dispose();
        picture.image = image;
        pictures.refresh();
        picture.reading = await _captures.read(
          encoded,
          meanings: meanings,
          now: _space.readNow(),
        );
      } catch (error, stack) {
        // One that cannot be opened is no picture, or of a kind the phone does
        // not know.
        if (picture.image != null) unawaited(reportError(error, stack));
      }
    }

    var reading = read(0);
    for (var index = 0; index < own.length; index++) {
      isRevealed.value = false;
      shown.value = index;
      await Future.wait([reading, Future<void>.delayed(_glance)]);
      if (isOver()) return;
      isRevealed.value = true;
      // The next is read while this one is looked at.
      if (index + 1 < own.length) reading = read(index + 1);
      await Future<void>.delayed(
        own[index].reading == null ? _look * .7 : _look,
      );
      if (isOver()) return;
    }
    unawaited(_picker.forget().catchError((_) {}));

    final known = await remembered;
    if (isOver()) return;
    final import = DutyImport.ofCaptures(
      [for (final picture in own) picture.reading],
      known: known,
      types: types,
    );
    if (import.months.isEmpty) {
      problem.value = _problemOf(import, own);
      step.value = ImportStep.start;
      _dropPictures();
      return;
    }
    final used = {for (final month in import.months) month.picture};
    for (final (index, picture) in own.indexed) {
      if (!used.contains(index)) picture.dispose();
    }
    _hold(import);
  }

  // ---------- The phone's calendar ----------

  late final AppLifecycleListener _returns;

  /// Whether the phone lets us look in its calendar. Null as long as that is
  /// not known.
  final isAllowed = RxnBool();

  /// Whether somebody said no to that, which only the phone's settings undo.
  final isRefused = false.obs;

  final isSearching = false.obs;

  /// Whose duties were found.
  final people = <PhoneRoster>[].obs;

  /// Which of them is the one who asks.
  final person = RxnInt();

  /// The answer may have changed in the settings.
  Future<void> _lookAgain() async {
    if (step.value != ImportStep.phone || isSearching.value) return;
    try {
      final allowed = await _phone.isAllowed;
      if (isClosed) return;
      isAllowed.value = allowed;
      if (allowed && isRefused.value) {
        isRefused.value = false;
        problem.value = null;
      }
    } catch (_) {
      // It is asked for again before anything is read.
    }
  }

  /// Looks for duties in the phone's calendar, once the phone allows it.
  Future<void> search() async {
    if (isSearching.value) return;
    if (isRefused.value) {
      await _openSettings();
      return;
    }
    isSearching.value = true;
    final run = ++_run;
    bool isOver() => isClosed || run != _run || step.value != ImportStep.phone;
    try {
      final allowed = await _phone.ask();
      if (isClosed) return;
      isAllowed.value = allowed;
      if (isOver()) return;
      if (!allowed) {
        isRefused.value = true;
        problem.value = '캘린더를 볼 수 없게 되어 있어요. 설정에서 허락하면 바로 찾아드려요';
        return;
      }
      problem.value = null;
      final known = await _memory.recall();
      final found = DutyNotes.byPerson(
        await _phone.around(currentMonth),
        types: _store.roster.value.usable,
        known: known,
      );
      final names = found.length < 2
          ? const <String, String>{}
          : await _phone.names();
      if (isOver()) return;
      people.value = [
        for (final (:calendars, :notes) in found)
          (
            calendars: [for (final id in calendars) names[id] ?? '이름 없는 캘린더'],
            notes: notes,
          ),
      ];
      person.value = null;
      switch (people.length) {
        case 0:
          problem.value = '근무를 찾지 못했어요. ‘데이’나 ‘N’처럼 짧은 제목으로 적어 둔 근무만 찾을 수 있어요';
        case 1:
          await _take(people.single);
        default:
          step.value = ImportStep.person;
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (!isOver()) {
        problem.value = '캘린더를 읽지 못했어요. 잠시 뒤에 다시 해주세요';
      }
    } finally {
      if (!isClosed) isSearching.value = false;
    }
  }

  /// Goes on with the duties of the one who was chosen.
  void takePerson() {
    if (person.value case final index?) unawaited(_take(people[index]));
  }

  Future<void> _take(PhoneRoster roster) async {
    final known = await _memory.recall();
    if (isClosed) return;
    _dropPictures();
    _hold(
      DutyImport.ofNotes(
        roster.notes,
        known: known,
        types: _store.roster.value.usable,
      ),
    );
  }

  // ---------- What was read ----------

  /// Leaving now leaves [import] behind, for whoever wants to go on with it.
  void _hold(DutyImport import) {
    _import.value = import;
    visit.left = (import: import, pictures: pictures.toList());
    resume();
  }

  static String _problemOf(DutyImport import, List<ImportPicture> pictures) {
    if (pictures.every((picture) => picture.image == null)) {
      return '그림을 열지 못했어요. 캡처나 JPG, PNG 그림으로 골라주세요';
    }
    if (import.blanks > 0) {
      return '달력은 찾았는데 근무 표시가 안 보여요. 근무가 적힌 화면으로 골라주세요';
    }
    final where = pictures.length > 1 ? '고른 그림에서' : '이 그림에선';
    return '$where 달력을 못 찾았어요. 한 달이 다 보이는 캡처로 골라주세요';
  }

  void _dropPictures() {
    for (final picture in pictures) {
      picture.dispose();
    }
    pictures.value = [];
  }

  final _import = Rxn<DutyImport>();
  DutyImport? get import => _import.value;

  /// The month on screen.
  ImportMonth? get month => _month.value;
  final _month = Rxn<ImportMonth>();

  /// The day of it that is being looked at.
  final openDay = RxnInt();

  DutyRoster get roster => _store.roster.value;

  /// The picture [month] was read from, if it was from one.
  ui.Image? imageOf(ImportMonth month) => switch (month.picture) {
    final index? => pictures.elementAtOrNull(index)?.image,
    null => null,
  };

  /// Goes on where the signs and days have questions left.
  void resume() {
    final import = _import.value;
    if (import == null) return;
    if (import.isAnswered) {
      check();
    } else {
      step.value = ImportStep.questions;
    }
  }

  void answer(ImportSign sign, SignAnswer answer) {
    _import.value!.answer(sign, answer);
    _import.refresh();
  }

  /// Shows the months, the first one with something to look at in front.
  void check() {
    final import = _import.value!;
    final next = import.months.firstWhereOrNull(
      (month) => !month.isMonthSure || openDaysOf(month).isNotEmpty,
    );
    show(next ?? import.months.last);
    step.value = ImportStep.check;
  }

  void show(ImportMonth month) {
    _month.value = month;
    _openFirst();
  }

  /// Opens the first day with a question. Which month it is comes before that.
  void _openFirst() {
    final month = _month.value!;
    openDay.value = month.isMonthSure ? openDaysOf(month).firstOrNull : null;
  }

  // ---------- Days ----------

  List<int> openDaysOf(ImportMonth month) =>
      _import.value!.openDays(month, roster: roster);

  /// How many days nobody could tell yet, in all months.
  int get openCount => _import.value!.months.fold(
    0,
    (count, month) => count + openDaysOf(month).length,
  );

  void toggleDay(int day) => openDay.value = openDay.value == day ? null : day;

  /// Settles the day that is being looked at. After one that had a question
  /// comes the next that has.
  void settle(String? typeId) {
    final (month, day) = (_month.value!, openDay.value!);
    final had = openDaysOf(month).contains(day);
    _import.value!.correct(month, day, typeId);
    if (had) {
      final left = openDaysOf(month);
      openDay.value =
          left.firstWhereOrNull((next) => next > day) ?? left.firstOrNull;
    }
    _import.refresh();
  }

  /// The month the picture does not name, null where all are known.
  ImportMonth? get undecidedMonth =>
      _import.value!.months.firstWhereOrNull((month) => !month.isMonthSure);

  void decideMonth(DateTime to) {
    _import.value!.move(_month.value!, to);
    _openFirst();
    _import.refresh();
  }

  void fillRest({required bool fills}) {
    _import.value!.fillRest(_month.value!, fills: fills);
    _import.refresh();
  }

  void keepRoster({required bool keeps}) {
    final month = _month.value!..keepsRoster = keeps;
    // What the roster keeps is nothing to look at.
    if (!openDaysOf(month).contains(openDay.value)) openDay.value = null;
    _import.refresh();
  }

  /// The duties everybody has, and those that are in this calendar.
  Set<String> get usedTypeIds => {
    'D', 'E', 'N', 'O', //
    for (final sign in _import.value!.signs) ?sign.typeId,
  };

  // ---------- Into the roster ----------

  /// What will change. A duty that was deleted since is none any more.
  Map<DateTime, String> get duties => {
    for (final MapEntry(:key, :value)
        in _import.value!.dutiesFor(roster).entries)
      if (roster.types.containsKey(value)) key: value,
  };

  void bringIn() {
    final import = _import.value!;
    final duties = this.duties;
    if (duties.isNotEmpty) {
      final roster = this.roster;
      final left = [
        for (final month in import.months)
          for (final day in openDaysOf(month))
            if (roster.dayOf(month.dateOf(day)).typeId == null) day,
      ].length;
      final months = {
        for (final day in duties.keys) DateTime.utc(day.year, day.month),
      };
      final current = currentMonth;
      visit.result = (
        before: _store.setDuties(duties),
        left: left,
        month: months.contains(current)
            ? current
            : months.reduce((a, b) => a.isAfter(b) ? a : b),
      );
    }
    _memory.learn(import.lessons);
    visit.left = null;
    AppUtils.back();
  }
}
