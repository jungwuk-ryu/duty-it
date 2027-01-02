import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_draft.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/picture_asking.dart';
import 'package:duty_it/app/modules/duty/models/upload_visit.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';
import 'package:duty_it/app/services/duty/text_reader.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:get/get.dart';

/// How far a photo is on its way to being the ward's roster.
enum UploadStep {
  photo,
  reading,

  /// Whose the rows are.
  names,

  /// What the signs stand for that nobody knows.
  signs,

  /// The month as everybody will see it.
  check,
}

/// Puts a roster in for the whole ward, from one photo of it. The photo is
/// read on this phone and forgotten: names and duties are all that goes on,
/// and that not before the person has seen them.
class WardUploadController extends GetxController with PictureAsking {
  WardUploadController({
    required this.visit,
    this.picker = const PicturePicker(),
    CaptureService? captures,
    this._texts = const TextReader(),
    this._memory = const SignMemory(),
  }) : _captures = captures ?? CaptureService();

  final UploadVisit visit;
  @override
  final PicturePicker picker;
  final CaptureService _captures;
  final TextReader _texts;
  final SignMemory _memory;

  final DutyStore _store = Get.find<DutyStore>();
  final DutySpaceController _space = Get.find<DutySpaceController>();
  late final WardKeeper _keeper = visit.ward ?? Get.find<FriendService>().ward;

  DateTime get today => AppUtils.calendarDay(_space.readNow());
  DutyRoster get roster => _store.roster.value;

  /// Null once somebody put me out of it meanwhile.
  Ward? get ward => _keeper.ward;

  final step = UploadStep.photo.obs;

  /// Whether going back leaves the page.
  bool get isFirstStep => step.value == UploadStep.photo;

  @override
  void onInit() {
    super.onInit();
    if (visit.resumed case (:final roster, :final picture)?) {
      _hold(roster, picture);
      resume();
    }
    unawaited(findCamera());
  }

  @override
  void onClose() {
    _run++;
    if (step.value == UploadStep.reading) forgetPictures();
    _dropPhoto();
    if (visit.left == null) picture?.dispose();
    super.onClose();
  }

  /// One step back. False where there is none left, on the first.
  bool back() {
    if (isFirstStep) return false;
    // It is on its way already.
    if (isSending.value) return true;
    step.value = switch (step.value) {
      UploadStep.signs => UploadStep.names,
      UploadStep.check when draft!.questions.isNotEmpty => UploadStep.signs,
      UploadStep.check => UploadStep.names,
      _ => UploadStep.photo,
    };
    if (isFirstStep) {
      _run++;
      forgetPictures();
      _dropPhoto();
    }
    return true;
  }

  /// What the back button does.
  void leaveStep() {
    if (!back()) AppUtils.back();
  }

  // ---------- Reading ----------

  /// The photo while it is read.
  final photo = Rxn<ui.Image>();

  /// The table on it, as soon as that is found.
  final found = Rxn<WardTable>();

  /// Counts up to stop the reading that is under way.
  int _run = 0;

  /// How long the photo is seen at least, and then what was found on it.
  static const _glance = Duration(milliseconds: 320);
  static const _look = Duration(milliseconds: 900);

  Future<void> pick() async => _read(await askForPictures(most: 1));

  Future<void> take() async => _read(await askForPhoto());

  Future<void> _read(List<PictureLoader> picked) async {
    if (picked.isEmpty) return;
    final run = ++_run;
    bool isOver() => isClosed || run != _run;
    _dropPhoto();
    problem.value = null;
    step.value = UploadStep.reading;

    final types = roster.usable;
    final remembered = _memory.recall();
    WardTable? table;
    try {
      final encoded = await picked.first();
      if (isOver()) return;
      if (encoded != null) {
        final image = await _captures.open(encoded);
        if (isOver()) return image.dispose();
        photo.value = image;
        final glance = Future<void>.delayed(_glance);
        table = await _captures.readTable(
          encoded,
          meanings: meaningsOf(types),
          now: _space.readNow(),
        );
        await glance;
      }
    } catch (error, stack) {
      // One that cannot be opened is no picture, or of a kind the phone does
      // not know.
      if (photo.value != null) unawaited(reportError(error, stack));
    }
    if (isOver()) return;
    if (table == null) {
      return _giveUp(
        photo.value == null
            ? '사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요'
            : '이 사진에선 근무표를 못 찾았어요. '
                  '날짜 줄과 칸 선이 모두 나오게, 위에서 똑바로 찍은 사진이 잘 읽혀요',
      );
    }

    found.value = table;
    final look = Future<void>.delayed(_look);
    final names = await _namesOn(table);
    final known = await remembered;
    final draft = WardDraft(
      table,
      read: names,
      known: known,
      types: types,
      asked: visit.month,
      today: today,
    );
    final picture = await _captures.show(table.picture);
    await look;
    if (isOver()) return picture.dispose();
    if (draft.isTooFar) {
      picture.dispose();
      final month = table.months.first;
      return _giveUp(
        '${table.isMonthWritten ? '${month.year}년 ${month.month}월 근무표예요. ' : ''}'
        '1년 안의 근무표만 올릴 수 있어요',
      );
    }
    forgetPictures();
    _dropPhoto();
    this.picture?.dispose();
    _hold(draft, picture);
    step.value = UploadStep.names;
  }

  /// Whose rows are whose, as far as this phone can read that.
  Future<TableNames> _namesOn(WardTable table) async {
    try {
      final names = table.names;
      final texts = names == null ? null : await _texts.read(names);
      if (texts == null) return TableNames.none;
      return TableNames.of(
        texts,
        [for (final row in table.rows) row.box],
        known: {
          for (final name in knownNames)
            name.replaceAll(RegExp(r'\s'), '').toUpperCase(),
        },
      );
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      return TableNames.none;
    }
  }

  void _giveUp(String problem) {
    forgetPictures();
    _dropPhoto();
    this.problem.value = problem;
    step.value = UploadStep.photo;
  }

  void _dropPhoto() {
    photo.value?.dispose();
    photo.value = null;
    found.value = null;
  }

  // ---------- What was read ----------

  final _draft = Rxn<WardDraft>();
  WardDraft? get draft => _draft.value;

  /// The rows of the photo laid flat, on which the places of [draft] are.
  ui.Image? picture;

  /// Leaving now leaves [draft] behind, for whoever wants to go on with it.
  void _hold(WardDraft draft, ui.Image picture) {
    this.picture = picture;
    _draft.value = draft;
    visit.left = (roster: draft, picture: picture);
    openCell.value = null;
    failure.value = null;
  }

  /// Goes on with what was read before.
  void resume() => step.value = UploadStep.names;

  // ---------- Names ----------

  /// How people here are called: those who came in, and all who were in the
  /// roster I put in last.
  List<String> get knownNames => {
    for (final member in ward?.members ?? const <WardMember>[]) member.name,
    for (final name in _keeper.rosterNames)
      if (name.isNotEmpty) name,
  }.toList();

  static const _mostSuggested = 8;

  /// Who [row] may be of those who have none yet, the likeliest first.
  List<String> suggestionsFor(int row) {
    final draft = this.draft!;
    final left = [
      for (final name in knownNames)
        if (!draft.has(name)) name,
    ];
    final typed = draft.nameOf(row);
    if (typed.isEmpty) {
      final before = _keeper.rosterNames.elementAtOrNull(row);
      return [
        if (left.contains(before)) before!,
        ...left.where((name) => name != before),
      ].take(_mostSuggested).toList();
    }
    return [
      for (final name in left)
        if (HangulSearch.finds(typed, name) || TableNames.areAlike(typed, name))
          name,
    ].take(_mostSuggested).toList();
  }

  /// Whether the names of the last time can be put in, which is only a help
  /// where the phone read none.
  bool get canFillNames =>
      draft!.people.isEmpty &&
      _keeper.rosterNames.where((name) => name.isNotEmpty).length > 1;

  /// Puts the names of the last time in, in their order.
  void fillNames() {
    final draft = this.draft!;
    for (final (row, name) in _keeper.rosterNames.indexed) {
      if (row < draft.table.rows.length) draft.rename(row, name);
    }
  }

  /// Goes on from the names.
  void takeNames() {
    if (draft!.isAnswered) {
      check();
    } else {
      step.value = UploadStep.signs;
    }
  }

  // ---------- Signs ----------

  void answer(WardSign sign, SignAnswer answer) {
    sign.settle(answer);
    _draft.refresh();
  }

  /// The duties everybody has, and those that are in this roster.
  Set<String> get usedTypeIds => {
    'D', 'E', 'N', 'O', //
    for (final sign in draft!.signs) ?sign.typeId,
  };

  // ---------- Days ----------

  /// The cell that is being looked at.
  final openCell = Rxn<RosterCell>();

  /// Shows the whole month, with the first cell that needs a look.
  void check() {
    _openFirst();
    failure.value = null;
    step.value = UploadStep.check;
  }

  /// Which month it is comes before the days.
  void _openFirst() {
    final draft = this.draft!;
    openCell.value = draft.month == null ? null : draft.open.firstOrNull;
  }

  void toggleCell(RosterCell cell) =>
      openCell.value = openCell.value == cell ? null : cell;

  /// Settles the cell that is being looked at. After one that needed it comes
  /// the next that does.
  void settle(String? typeId) {
    final draft = this.draft!;
    final cell = openCell.value!;
    final neededIt = draft.doubtAt(cell) != null;
    draft.correct(cell, typeId);
    if (neededIt) {
      final left = draft.open;
      openCell.value =
          left.firstWhereOrNull(
            (next) =>
                next.row > cell.row ||
                next.row == cell.row && next.day > cell.day,
          ) ??
          left.firstOrNull;
    }
    _draft.refresh();
  }

  void decideMonth(DateTime month) {
    draft!.month = month;
    _openFirst();
    _draft.refresh();
  }

  void fillRest({required bool fills}) {
    draft!.fillRest(fills: fills);
    _draft.refresh();
  }

  // ---------- Into the ward ----------

  final isSending = false.obs;

  /// Why it did not get there.
  final failure = RxnString();

  Future<void> upload() async {
    final draft = this.draft!;
    final month = draft.month;
    if (month == null || isSending.value) return;
    isSending.value = true;
    failure.value = null;
    final result = await _keeper.upload(
      draft.toSheet(roster.types),
      names: [
        for (var row = 0; row < draft.table.rows.length; row++)
          draft.nameOf(row),
      ],
    );
    if (isClosed) return;
    isSending.value = false;
    switch (result) {
      case RequestSuccess():
        _memory.learn(draft.lessons);
        visit
          ..uploaded = month
          ..left = null;
        AppUtils.back();
      case final RequestFail fail:
        const otherwise = '올리지 못했어요. 잠시 뒤 다시 해 주세요';
        failure.value = fail.response?.statusCode == HttpStatus.badRequest
            // Something in the roster itself, which it tells.
            ? fail.serverFail?.message ?? otherwise
            : WardWords.problem(fail, otherwise);
    }
  }
}
