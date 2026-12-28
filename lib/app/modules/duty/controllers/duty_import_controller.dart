import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/capture/ward_table.dart';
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
  /// How it goes, and which captures to take.
  start,

  /// The same for a photo of the ward's roster.
  photo,
  reading,

  /// Whose row of that roster to bring in.
  row,

  /// Looking in the phone's calendar instead.
  phone,

  /// Whose duties are meant, where the phone has those of several people.
  person,

  /// The signs only the person can explain.
  questions,

  /// The months as they will be.
  check,
}

/// Brings in duties from pictures of another calendar, from a photo of the
/// ward's roster or from the phone's calendar. Nothing goes into the roster
/// before the person has seen it and says so.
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

  ImportStep get _firstStep => _startOf(visit.source);

  static ImportStep _startOf(ImportSource source) => switch (source) {
    ImportSource.captures => ImportStep.start,
    ImportSource.photo => ImportStep.photo,
    ImportSource.phone => ImportStep.phone,
  };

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
    } else if (visit.source == ImportSource.phone) {
      unawaited(_lookAgain());
    }
    unawaited(_findCamera());
  }

  @override
  void onClose() {
    _run++;
    _returns.dispose();
    if (step.value == ImportStep.reading) _forgetPicked();
    _dropTable();
    if (visit.left == null) _dropPictures();
    super.onClose();
  }

  /// One step back. False where there is none left, on the first.
  bool back() {
    if (isFirstStep) return false;
    switch (step.value) {
      case ImportStep.reading:
        _run++;
        _forgetPicked();
        _dropPictures();
        step.value = _startOf(source);
      case ImportStep.start || ImportStep.photo || ImportStep.phone:
        _goTo(_firstStep);
      case ImportStep.row:
        _run++;
        step.value = _startOf(source);
      case ImportStep.person:
        step.value = ImportStep.phone;
      case ImportStep.check when import!.questions.isNotEmpty:
        step.value = ImportStep.questions;
      case ImportStep.questions || ImportStep.check:
        step.value = switch (import!.source) {
          ImportSource.photo when (table.value?.rows.length ?? 0) > 1 =>
            ImportStep.row,
          ImportSource.phone when people.length > 1 => ImportStep.person,
          final source => _startOf(source),
        };
    }
    return true;
  }

  /// What the back button does.
  void leaveStep() {
    if (!back()) AppUtils.back();
  }

  /// Changes over to where else duties may be.
  void _goTo(ImportStep source) {
    problem.value = null;
    step.value = source;
  }

  void usePictures() => _goTo(ImportStep.start);

  void usePhoto() => _goTo(ImportStep.photo);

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

  /// What the pictures were picked as.
  ImportSource source = ImportSource.captures;

  /// Whether the phone can take a photo here and now.
  final canTake = false.obs;

  Future<void> _findCamera() async {
    try {
      final canTake = await _picker.canTake;
      if (!isClosed) this.canTake.value = canTake;
    } catch (_) {
      // There is still the library to pick from.
    }
  }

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

  /// Lets the person pick what the page is about: captures, or one photo.
  Future<void> pick() {
    final isForRoster = step.value == ImportStep.photo;
    return _readFrom(
      () => _picker.pick(most: isForRoster ? 1 : PicturePicker.most),
      isForRoster ? ImportSource.photo : ImportSource.captures,
      otherwise: '사진첩을 열지 못했어요. 잠시 뒤에 다시 해주세요',
    );
  }

  /// Lets the person take a photo of the roster.
  Future<void> take() => _readFrom(
    _picker.take,
    ImportSource.photo,
    otherwise: '카메라를 열지 못했어요. 찍어 둔 사진을 골라주세요',
  );

  /// Reads what comes out of [open], or says [otherwise].
  Future<void> _readFrom(
    Future<List<PictureLoader>> Function() open,
    ImportSource source, {
    required String otherwise,
  }) async {
    if (_isPicking) return;
    _isPicking = true;
    final List<PictureLoader> picked;
    try {
      picked = await open();
    } on CameraRefused {
      if (!isClosed) {
        problem.value = '카메라를 쓸 수 없게 되어 있어요. 설정에서 허락하거나 찍어 둔 사진을 골라주세요';
      }
      return;
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (!isClosed) problem.value = otherwise;
      return;
    } finally {
      _isPicking = false;
    }
    if (isClosed || picked.isEmpty) return;
    this.source = source;
    await _read(picked);
  }

  Future<void> _read(List<PictureLoader> loaders) async {
    final run = ++_run;
    bool isOver() => isClosed || run != _run;
    _dropPictures();
    _dropTable();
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
    WardTable? table;
    Future<void> read(int index) async {
      final picture = own[index];
      try {
        final encoded = await loaders[index]();
        if (encoded == null || isOver()) return;
        final image = await _captures.open(encoded);
        if (isOver()) return image.dispose();
        picture.image = image;
        pictures.refresh();
        final now = _space.readNow();
        Future<WardTable?> asRoster() =>
            _captures.readTable(encoded, meanings: meanings, now: now);
        if (source == ImportSource.photo) table = await asRoster();
        if (table != null || isOver()) return;
        picture.reading = await _captures.read(
          encoded,
          meanings: meanings,
          now: now,
        );
        // Whoever has a single picture may have come with it to the page that
        // is for the other kind.
        if (picture.reading == null &&
            own.length == 1 &&
            source == ImportSource.captures &&
            !isOver()) {
          table = await asRoster();
        }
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
      if (table case final table?) {
        _forgetPicked();
        await _askForRow(table, isOver);
        return;
      }
      isRevealed.value = true;
      // The next is read while this one is looked at.
      if (index + 1 < own.length) reading = read(index + 1);
      await Future<void>.delayed(
        own[index].reading == null ? _look * .7 : _look,
      );
      if (isOver()) return;
    }
    _forgetPicked();

    final known = await remembered;
    if (isOver()) return;
    final import = DutyImport.ofCaptures(
      [for (final picture in own) picture.reading],
      known: known,
      types: types,
    );
    if (import.months.isEmpty) {
      problem.value = _problemOf(import, own);
      step.value = _startOf(source);
      _dropPictures();
      return;
    }
    final used = {for (final month in import.months) month.picture};
    for (final (index, picture) in own.indexed) {
      if (!used.contains(index)) picture.dispose();
    }
    _hold(import);
  }

  void _forgetPicked() => unawaited(_picker.forget().catchError((_) {}));

  // ---------- The ward's roster ----------

  /// The roster on the photo. There are others on it, so it is gone as soon as
  /// the page is.
  final table = Rxn<WardTable>();

  /// Its rows, laid flat.
  ui.Image? tableImage;

  /// The one that was said to be the person's own, by its place.
  final row = RxnInt();

  /// The one [import] is of.
  int? _takenRow;

  void _dropTable() {
    tableImage?.dispose();
    tableImage = null;
    table.value = null;
    row.value = _takenRow = null;
  }

  /// Asks for the row, where there is more than one.
  Future<void> _askForRow(WardTable table, bool Function() isOver) async {
    final image = await _captures.show(table.picture);
    if (isOver()) return image.dispose();
    tableImage = image;
    this.table.value = table;
    if (table.rows.length > 1) {
      step.value = ImportStep.row;
    } else {
      row.value = 0;
      await takeRow();
    }
  }

  /// Goes on with the row that was chosen, and nothing of the others.
  Future<void> takeRow() async {
    final (table, row) = (this.table.value, this.row.value);
    if (table == null || row == null) return;
    // Whoever only had another look at it keeps what was put right already.
    if (row == _takenRow) return resume();
    final run = _run;
    final (:reading, :picture) = table.monthOf(table.rows[row]);
    final image = await _captures.show(picture);
    final known = await _memory.recall();
    if (isClosed || run != _run) return image.dispose();
    _dropPictures();
    _takenRow = row;
    pictures.value = [
      ImportPicture()
        ..image = image
        ..reading = reading,
    ];
    _hold(
      DutyImport.ofCaptures(
        [reading],
        known: known,
        types: _store.roster.value.usable,
        source: ImportSource.photo,
      ),
    );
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

  String _problemOf(DutyImport import, List<ImportPicture> pictures) {
    if (pictures.every((picture) => picture.image == null)) {
      return '그림을 열지 못했어요. 캡처나 JPG, PNG 그림으로 골라주세요';
    }
    if (source == ImportSource.photo) {
      return '이 사진에선 근무표를 못 찾았어요. '
          '날짜 줄과 칸 선이 모두 나오게, 위에서 똑바로 찍은 사진이 잘 읽혀요';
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
