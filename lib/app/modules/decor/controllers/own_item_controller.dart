import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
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
}

/// How the thing is told from the rest of the photo.
enum CutBy {
  /// By tapping what the phone found.
  tapping,

  /// By a line around it.
  drawing,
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

  /// Whether going back leaves the page.
  bool get isFirstStep => step.value == MakeStep.photo;

  /// Whether the phone finds things by itself, on any photo.
  final canFind = false.obs;

  @override
  void onInit() {
    super.onInit();
    unawaited(_askPhone());
    unawaited(_plus?.check());
  }

  Future<void> _askPhone() async {
    final canFind = await _finder.canFind;
    if (!isClosed) this.canFind.value = canFind;
  }

  @override
  void onClose() {
    _run++;
    forgetPictures();
    _dropPhoto();
    name.dispose();
    super.onClose();
  }

  /// One step back, or the last thing that was chosen. False where there is
  /// nothing left to go back to.
  bool back() {
    switch (step.value) {
      case MakeStep.photo:
        return false;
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
    choice.value = things == null || things.isEmpty
        ? null
        : ThingChoice(things);
    by.value = choice.value == null ? CutBy.drawing : CutBy.tapping;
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
    outlines.clear();
    news.value = null;
    isLooking.value = false;
    isCutting.value = false;
    looks.clear();
    _suggested = '';
    name.clear();
  }

  // ---------- What of it ----------

  final by = CutBy.drawing.obs;

  /// The things to tap. Null where the phone found none.
  final choice = Rxn<ThingChoice>();

  /// The lines that were drawn, each in place of the one before it.
  final outlines = <Outlined>[].obs;

  /// Whether the edge of the thing is looked for inside of the line.
  final snaps = true.obs;

  /// Whether the thing in the last line is still being looked for.
  final isCutting = false.obs;

  /// What came of the last tap or line.
  final news = RxnString();

  /// What is chosen, to be drawn over the photo.
  final stencil = Rxn<ui.Image>();

  /// What is chosen; null for nothing.
  CutMask? get mask => switch (by.value) {
    CutBy.tapping => choice.value?.mask,
    CutBy.drawing => switch (outlines.lastOrNull) {
      final last? => (snaps.value ? last.thing : null) ?? last.all,
      null => null,
    },
  };

  bool get canUndo => switch (by.value) {
    CutBy.tapping => choice.value?.canUndo ?? false,
    CutBy.drawing => isCutting.value || outlines.isNotEmpty,
  };

  void cutBy(CutBy next) {
    if (next == by.value) return;
    HapticFeedback.selectionClick();
    _stopCutting();
    by.value = next;
    news.value = null;
    _show();
  }

  void undo() {
    HapticFeedback.selectionClick();
    switch (by.value) {
      case CutBy.tapping:
        choice
          ..value!.undo()
          ..refresh();
      case CutBy.drawing when isCutting.value:
        _stopCutting();
      case CutBy.drawing:
        outlines.removeLast();
    }
    news.value = null;
    _show();
  }

  /// A tap on a place of the photo.
  void tap(double x, double y) {
    final choice = this.choice.value;
    if (choice == null) return;
    final (:outcome, :thing) = choice.tap(x, y);
    final name = thing == null ? '' : choice.names[thing];
    news.value = switch (outcome) {
      TapOutcome.added => '$name${KoreanParticle.object(name)} 골랐어요',
      TapOutcome.widened => '$name까지 넓혔어요',
      TapOutcome.nothingLeft => '더 넓힐 게 없어요',
      TapOutcome.missed => '여기엔 고를 게 없어요. 물건을 눌러요',
    };
    if (thing == null) return;
    HapticFeedback.selectionClick();
    this.choice.refresh();
    _show();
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

  /// Takes what is inside of [line], and shows it.
  Future<void> outline(Outline line) async {
    final pixels = _pixels;
    if (pixels == null) return;
    final isOver = _begin();
    isCutting.value = true;
    news.value = null;
    Outlined? found;
    try {
      found = await _workshop.outline(pixels, line);
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (isOver()) return;
    isCutting.value = false;
    if (found?.all == null) {
      news.value = '조금 더 크게, 한 바퀴 둘러요';
      return;
    }
    HapticFeedback.selectionClick();
    outlines.add(found!);
    await _show();
  }

  void _stopCutting() {
    if (!isCutting.value) return;
    _run++;
    isCutting.value = false;
  }

  /// All of the photo, for whoever cannot draw on it.
  void takeAll() {
    final photo = this.photo.value;
    if (photo == null || isLooking.value) return;
    _stopCutting();
    final (width, height) = (photo.width, photo.height);
    final all = CutMask(
      Uint8List(width * height)..fillRange(0, width * height, 255),
      width: width,
      height: height,
    );
    by.value = CutBy.drawing;
    outlines.add((thing: null, all: all));
    news.value = '사진 전체를 골랐어요';
    _show();
  }

  void snap({required bool snaps}) {
    if (snaps == this.snaps.value) return;
    HapticFeedback.selectionClick();
    this.snaps.value = snaps;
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
    if (pixels == null || mask == null || isCutting.value) return;
    final isOver = _begin();
    news.value = null;
    problem.value = null;
    looks.clear();
    final suggested = by.value == CutBy.tapping
        ? choice.value!.nameWithin(OwnItem.maxName)
        : '';
    // What somebody wrote themselves stays.
    if (name.text == _suggested) name.text = suggested;
    _suggested = suggested;
    step.value = MakeStep.look;
    for (final look in OwnLook.values) {
      unawaited(_make(pixels, mask, look, isOver));
    }
  }

  Future<void> _make(
    Pixels pixels,
    CutMask mask,
    OwnLook look,
    bool Function() isOver,
  ) async {
    ReadyItem? ready;
    try {
      if (await _workshop.make(pixels, mask, look) case final made?) {
        ready = (
          file: made.file,
          picture: await PrivatePictures.open(made.file),
        );
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (isOver()) return;
    looks[look] = ready;
    if (looks.length < OwnLook.values.length || this.ready != null) return;
    // What is too fine for one look may do for another.
    for (final other in OwnLook.values) {
      if (looks[other] == null) continue;
      this.look.value = other;
      return;
    }
    step.value = MakeStep.cut;
    news.value = _failed;
  }

  void takeLook(OwnLook next) {
    if (next == look.value) return;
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

  /// How many there is room for; null while nobody knows.
  int? get slots => _plus?.itemSlots;
  bool get isFull => switch (slots) {
    final slots? => items.length >= slots,
    null => false,
  };

  /// Keeps the item and leaves with it. Whether there is an account and a free
  /// place for it is looked at before.
  Future<void> save() async {
    final ready = this.ready;
    if (ready == null || isSaving.value) return;
    isSaving.value = true;
    problem.value = null;
    try {
      visit.made = await _book.addItem(
        ready.file,
        name: nameToSave,
        look: look.value,
      );
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (isClosed) return;
      isSaving.value = false;
      problem.value = '기기에 저장하지 못했어요. 저장 공간을 확인해주세요';
      return;
    }
    if (isClosed) return;
    HapticFeedback.mediumImpact();
    AppUtils.back();
  }

  /// Knows what the account that signed in just now has room for.
  Future<void> learnSlots() async => _plus?.check();
}
