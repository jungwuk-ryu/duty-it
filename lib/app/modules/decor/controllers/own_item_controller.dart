import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/modules/duty/controllers/picture_asking.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/pictures/item_workshop.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:duty_it/app/services/pictures/thing_finder.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// How far a photo is on its way to being an item.
enum MakeStep {
  photo,

  /// What of it is meant.
  cut,

  /// What it is made to look like.
  look,

  /// It is kept, and shown to whoever made it.
  made,
}

/// An item that is not kept yet.
typedef ReadyItem = ({Uint8List file, OwnPicture picture});

/// Makes an item for the calendar of something on a photo. The photo is worked
/// on here and forgotten: nothing but the item goes on.
class OwnItemController extends GetxController with PictureAsking {
  OwnItemController({
    required this.visit,
    this.picker = const PicturePicker(),
    this._finder = const ThingFinder(),
    this._workshop = const ItemWorkshop(),
  });

  final OwnItemVisit visit;
  @override
  final PicturePicker picker;
  final ThingFinder _finder;
  final ItemWorkshop _workshop;

  final DecorBook _book = Get.find<DecorBook>();
  PlusService? get _plus => PlusService.current;

  final step = MakeStep.photo.obs;

  /// Whether a swipe from the edge leaves the page. Where a finger tears a
  /// pack open it does not.
  bool get isFirstStep => step.value == MakeStep.photo;

  @override
  void onInit() {
    super.onInit();
    unawaited(_plus?.check());
  }

  @override
  void onClose() {
    _run++;
    forgetPictures();
    _dropPhoto();
    _portrait?.dispose();
    name.dispose();
    super.onClose();
  }

  /// One step back, or the last thing that was chosen. False where there is
  /// nothing left to go back to.
  bool back() {
    switch (step.value) {
      case MakeStep.photo:
        return false;
      case MakeStep.made:
        AppUtils.back();
      case MakeStep.cut when canUndo:
        undo();
      case MakeStep.cut:
        _run++;
        forgetPictures();
        _dropPhoto();
        step.value = MakeStep.photo;
      // It is on its way already.
      case MakeStep.look when isSaving.value:
        break;
      case MakeStep.look:
        _run++;
        step.value = MakeStep.cut;
    }
    return true;
  }

  /// What the back button does.
  void leaveStep() {
    if (!back()) AppUtils.back();
  }

  /// Counts up to stop whatever is under way.
  int _run = 0;

  bool Function() _begin() {
    final run = ++_run;
    return () => isClosed || run != _run;
  }

  // ---------- The photo ----------

  Pixels? _pixels;

  /// The photo, once it is open.
  final photo = Rxn<ui.Image>();

  /// Whether the phone still looks at it.
  final isLooking = false.obs;

  /// Whether the phone cannot tell if a screen or a paper is on the photo.
  final isUnsure = false.obs;

  static const _papers =
      '화면이나 서류가 찍힌 사진 같아요. '
      '환자 정보가 보일 수 있어서 스티커로 만들지 않아요';

  Future<void> pick() async {
    final picked = await askForPictures(most: 1);
    if (picked.isEmpty) return;
    final isOver = _begin();
    _dropPhoto();
    problem.value = null;
    isLooking.value = true;
    step.value = MakeStep.cut;

    OpenPhoto? open;
    bool? isPaper;
    List<FoundThing>? things;
    try {
      final encoded = await picked.first();
      if (isOver()) return;
      if (encoded != null) {
        open = await _workshop.open(encoded);
        if (isOver()) return open.image.dispose();
        _pixels = open.pixels;
        photo.value = open.image;
        (isPaper, things) = await (
          _finder.isPaper(open.pixels),
          _finder.find(open.pixels),
        ).wait;
      }
    } catch (error, stack) {
      // One that cannot be opened is no picture, or of a kind the phone does
      // not know. One that could be can still be cut by hand.
      if (open != null) unawaited(reportError(error, stack));
    }
    if (isOver()) return;
    if (open == null || (isPaper ?? false)) {
      forgetPictures();
      _dropPhoto();
      problem.value = open == null
          ? '사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요'
          : _papers;
      step.value = MakeStep.photo;
      return;
    }
    forgetPictures();
    isUnsure.value = isPaper == null;
    choice.value = ThingChoice(things ?? const []);
    isLooking.value = false;
    _show();
  }

  void _dropPhoto() {
    photo.value?.dispose();
    photo.value = null;
    stencil.value?.dispose();
    stencil.value = null;
    _pixels = null;
    choice.value = null;
    news.value = null;
    isLooking.value = false;
    _stopCutting();
    _forgetLooks();
    _suggested = '';
    name.clear();
  }

  // ---------- What of it ----------

  /// What is chosen. Null while there is no photo to choose on.
  final choice = Rxn<ThingChoice>();

  /// How many touches and lines are still being looked into.
  final _cuts = 0.obs;
  Future<void> _lastCut = Future.value();

  /// Whether something is still being looked for.
  bool get isCutting => _cuts.value > 0;

  /// What came of the last tap or line.
  final news = RxnString();

  /// What is chosen, to be drawn over the photo.
  final stencil = Rxn<ui.Image>();

  /// What is chosen; null for nothing.
  CutMask? get mask => choice.value?.mask;

  bool get canUndo => isCutting || (choice.value?.canUndo ?? false);

  void undo() {
    HapticFeedback.selectionClick();
    news.value = null;
    if (isCutting) return _stopCutting();
    choice
      ..value!.undo()
      ..refresh();
    _show();
  }

  /// A tap on a place of the photo. It adds what is there.
  Future<void> tap(double x, double y) async {
    final choice = this.choice.value;
    if (choice == null) return;
    final (:outcome, :thing) = choice.tap(x, y);
    if (outcome == TapOutcome.missed) return _touch(x, y);
    final name = thing == null ? '' : choice.names[thing];
    news.value = switch (outcome) {
      TapOutcome.widened => '$name까지 넓혔어요',
      TapOutcome.nothingLeft => _nothingLeft,
      _ => '$name${KoreanParticle.object(name)} 골랐어요',
    };
    if (thing == null) return;
    HapticFeedback.selectionClick();
    this.choice.refresh();
    await _show();
  }

  static const _nothingLeft = '더 넓힐 게 없어요. 다른 데를 누르거나 둘러요';

  /// Looks by the colours for what the phone did not find.
  Future<void> _touch(double x, double y) {
    bool isThere() => mask?.holds(x.round(), y.round()) ?? false;
    return _mark(
      (pixels) => _workshop.touch(pixels, x, y, chosen: mask),
      orElse: () => isThere() ? _nothingLeft : '여기선 못 찾았어요. 손가락으로 한 바퀴 둘러요',
    );
  }

  /// Adds what is inside of [line].
  Future<void> outline(Outline line) => _mark(
    (pixels) => _workshop.outline(pixels, line),
    orElse: () => '조금 더 크게, 한 바퀴 둘러요',
  );

  /// Adds what [find] comes up with, after all that was asked for before.
  Future<void> _mark(
    Future<MarkedPart?> Function(Pixels pixels) find, {
    required String Function() orElse,
  }) {
    final pixels = _pixels;
    if (pixels == null) return Future.value();
    final run = _run;
    bool isOver() => isClosed || run != _run;
    _cuts.value++;
    news.value = null;
    return _lastCut = _lastCut.then((_) async {
      if (isOver()) return;
      MarkedPart? found;
      try {
        found = await find(pixels);
      } catch (error, stack) {
        unawaited(reportError(error, stack));
      }
      if (isOver()) return;
      _cuts.value--;
      if (found == null) {
        news.value = orElse();
        return;
      }
      HapticFeedback.selectionClick();
      news.value = choice.value!.isEmpty ? '골랐어요' : '더했어요';
      choice
        ..value!.add(found)
        ..refresh();
      await _show();
    });
  }

  void _stopCutting() {
    if (!isCutting) return;
    _run++;
    _cuts.value = 0;
  }

  /// Takes one of the found things, or puts it back.
  void toggle(int thing) {
    final choice = this.choice.value!..toggle(thing);
    HapticFeedback.selectionClick();
    final name = choice.names[thing];
    news.value =
        '$name${KoreanParticle.object(name)} '
        '${choice.isChosen(thing) ? '골랐어요' : '뺐어요'}';
    this.choice.refresh();
    _show();
  }

  /// All of the photo, for whoever cannot see what is on it.
  void takeAll() {
    final photo = this.photo.value;
    final choice = this.choice.value;
    if (photo == null || choice == null || isLooking.value) return;
    _stopCutting();
    final (width, height) = (photo.width, photo.height);
    choice.add(
      MarkedPart(
        all: CutMask(
          Uint8List(width * height)..fillRange(0, width * height, 255),
          width: width,
          height: height,
        ),
      ),
    );
    news.value = '사진 전체를 골랐어요';
    this.choice.refresh();
    _show();
  }

  /// Takes the thing in the last line, or all that is in there.
  void snap({required bool snaps}) {
    final choice = this.choice.value;
    if (choice == null || choice.lastLine?.snaps == snaps) return;
    HapticFeedback.selectionClick();
    choice.snapLast(snaps: snaps);
    this.choice.refresh();
    _show();
  }

  int _shown = 0;

  Future<void> _show() async {
    final turn = ++_shown;
    final mask = this.mask;
    final next = mask == null ? null : await _workshop.stencil(mask);
    if (isClosed || turn != _shown || photo.value == null) {
      next?.dispose();
      return;
    }
    stencil.value?.dispose();
    stencil.value = next;
  }

  // ---------- What it looks like ----------

  final look = OwnLook.soft.obs;
  final finish = const StickerFinish().obs;

  /// The item in each look, before it is finished.
  final _plain = <OwnLook, Pixels>{};

  /// The item in each look, as they get ready. Null for one that could not be
  /// made.
  final looks = <OwnLook, ReadyItem?>{}.obs;

  /// What it is to be called.
  final name = TextEditingController();
  String _suggested = '';

  static const _failed = '여기선 스티커를 만들지 못했어요. 다른 데를 골라주세요';

  /// Goes on with what is chosen, and makes the item in every look.
  void takeCut() {
    final (pixels, mask) = (_pixels, this.mask);
    if (pixels == null || mask == null || isCutting) return;
    final isOver = _begin();
    news.value = null;
    problem.value = null;
    _forgetLooks();
    final suggested = choice.value!.nameWithin(OwnItem.maxName);
    // What somebody wrote themselves stays.
    if (name.text == _suggested) name.text = suggested;
    _suggested = suggested;
    step.value = MakeStep.look;
    for (final look in OwnLook.values) {
      unawaited(_make(pixels, mask, look, isOver));
    }
  }

  void _forgetLooks() {
    looks.clear();
    _plain.clear();
  }

  Future<void> _make(
    Pixels pixels,
    CutMask mask,
    OwnLook look,
    bool Function() isOver,
  ) async {
    Pixels? plain;
    try {
      plain = await _workshop.make(pixels, mask, look);
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (isOver()) return;
    if (plain != null) _plain[look] = plain;
    await _finish(look, isOver);
    if (isOver()) return;
    if (looks.length < OwnLook.values.length || ready != null) return;
    // What is too fine for one look may do for another.
    for (final other in OwnLook.values) {
      if (looks[other] == null) continue;
      this.look.value = other;
      return;
    }
    step.value = MakeStep.cut;
    news.value = _failed;
  }

  /// Finishes the item in [look] as it is wanted by then.
  Future<void> _finish(OwnLook look, bool Function() isOver) async {
    final plain = _plain[look];
    ReadyItem? ready;
    StickerFinish wanted;
    do {
      wanted = finish.value;
      if (plain == null) break;
      try {
        final made = await _workshop.finish(plain, look, wanted);
        if (isOver()) return;
        ready = (
          file: made.file,
          picture: await PrivatePictures.open(made.file),
        );
      } catch (error, stack) {
        unawaited(reportError(error, stack));
      }
      if (isOver()) return;
    } while (wanted != finish.value);
    looks[look] = ready;
  }

  Future<void> _lastFinish = Future.value();

  /// Gives the item another border, or has it printed on something else.
  void takeFinish(StickerFinish next) {
    if (next == finish.value || isSaving.value) return;
    HapticFeedback.selectionClick();
    finish.value = next;
    final run = _run;
    bool isOver() => isClosed || run != _run || next != finish.value;
    _lastFinish = () async {
      // What is looked at comes first.
      for (final look in {this.look.value, ...OwnLook.values}) {
        if (isOver()) return;
        if (_plain.containsKey(look)) await _finish(look, isOver);
      }
    }();
  }

  void takeLook(OwnLook next) {
    if (next == look.value || isSaving.value) return;
    HapticFeedback.selectionClick();
    look.value = next;
  }

  ReadyItem? get ready => looks[look.value];

  String get nameToSave => switch (name.text.trim()) {
    '' => OwnItem.nameless,
    final name => name,
  };

  // ---------- Among my items ----------

  final isSaving = false.obs;

  bool get isSignedIn => _plus?.isSignedIn ?? false;

  List<OwnItem> get items => _book.decor.value.own.values.toList();

  /// How many there are besides the one that is made here, also once that is
  /// one of them.
  int get others => _others ?? items.length;
  int? _others;

  /// How many there is room for; null while nobody knows.
  int? get slots => _plus?.itemSlots;
  bool get isFull => switch (slots) {
    final slots? => others >= slots,
    null => false,
  };

  /// Keeps the item and shows it. Whether there is an account and a free
  /// place for it is looked at before.
  Future<void> save() async {
    if (this.ready == null || isSaving.value) return;
    _others = items.length;
    isSaving.value = true;
    problem.value = null;
    // It may still be on the way.
    await _lastFinish;
    if (isClosed) return;
    final ready = this.ready;
    if (ready == null) return _stopSaving();
    final portrait = _drawPortrait();
    try {
      visit.made = await _book.addItem(
        ready.file,
        name: nameToSave,
        look: look.value,
      );
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (isClosed) return;
      _stopSaving();
      problem.value = '기기에 저장하지 못했어요. 저장 공간을 확인해주세요';
      return;
    }
    await portrait;
    if (isClosed) return;
    step.value = MakeStep.made;
  }

  void _stopSaving() {
    _others = null;
    isSaving.value = false;
  }

  /// The item that was kept, as large as it can be shown.
  ui.Image? _portrait;
  ui.Image get shownLarge => _portrait ?? ready!.picture.image;

  Future<void> _drawPortrait() async {
    final (pixels, mask) = (_pixels, this.mask);
    if (pixels == null || mask == null) return;
    try {
      final drawn = await _workshop.portrait(
        pixels,
        mask,
        look.value,
        finish.value,
      );
      if (isClosed) return drawn?.dispose();
      _portrait = drawn;
    } catch (error, stack) {
      // The item itself does as well.
      unawaited(reportError(error, stack));
    }
  }

  /// Knows what the account that signed in just now has room for.
  Future<void> learnSlots() async => _plus?.check();
}
