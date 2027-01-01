import 'dart:async';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/phone_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Keeps the pages of the diary closed until the phone's owner was there.
///
/// It is on from the first page, and asks for nothing while none is written.
/// The phone's own lock does the asking; on a phone without one the pages lie
/// open.
class DiaryLock extends GetxService with WidgetsBindingObserver {
  DiaryLock({
    required this._book,
    LocalBox? box,
    this._phone = const PhoneLock(),
    this._now = DateTime.now,
  }) : _box = box ?? LocalBox(DiaryBook.boxName);

  static DiaryLock? get current =>
      Get.isRegistered<DiaryLock>() ? Get.find<DiaryLock>() : null;

  static const _key = 'lock';

  /// How long the app may be left with the pages open: enough to look something
  /// up, or to answer the door.
  static const grace = Duration(minutes: 1);

  final DiaryBook _book;
  final LocalBox _box;
  final PhoneLock _phone;
  final DateTime Function() _now;

  /// How the owner is asked for. Null on a phone without a lock.
  final way = Rxn<UnlockWay>();

  /// Whether that is known yet. Until then nothing is shown.
  final _isKnown = false.obs;

  final isOn = true.obs;

  /// Whether the owner was there, or nothing was written yet.
  final isOpen = false.obs;

  /// Whether the app is being left, when the iPhone takes a picture of it.
  final isOutOfSight = false.obs;

  DateTime? _leftAt;
  Future<void>? _looking;
  Future<bool>? _asking;
  Worker? _recents;

  /// Whether the pages are to be covered until the owner was there.
  bool get isLocked =>
      isOn.value &&
      !isOpen.value &&
      _book.pages.value.isNotEmpty &&
      (!_isKnown.value || way.value != null);

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _looking = _start();
    if (defaultTargetPlatform == TargetPlatform.android) {
      _recents = everAll([way, isOn, isOpen, _book.pages], (_) => _keepOut());
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _recents?.dispose();
    super.onClose();
  }

  Future<void> _start() async {
    await _box.initStorage;
    isOn.value = _box.read<bool>(_key) ?? true;
    await _look();
  }

  Future<void> _look() async {
    try {
      way.value = await _phone.way();
    } catch (error, stack) {
      // Closed for good would be worse than open: nobody else can open it.
      unawaited(
        reportError('Phone lock unknown (${error.runtimeType})', stack),
      );
    }
    _isKnown.value = true;
  }

  /// Opens the pages, and tells whether they are. The owner is asked for where
  /// they are closed.
  Future<bool> open() async {
    if (!_isKnown.value) await _looking;
    if (isLocked) return askForOwner();
    // The first page is not to close on whoever is writing it.
    return isOpen.value = true;
  }

  /// Whether the owner is there right now, even where the pages are open
  /// already. A phone without a lock knows no owner, and lets anybody.
  Future<bool> askForOwner() =>
      _asking ??= _ask().whenComplete(() => _asking = null);

  Future<bool> _ask() async {
    if (!_isKnown.value) await _looking;
    if (way.value == null) return isOpen.value = true;
    try {
      if (!await _phone.unlock('일지를 열려면 본인 확인이 필요해요')) return false;
      // Some phones ask on a page of their own. Being there is not being away.
      _leftAt = null;
      return isOpen.value = true;
    } catch (error, stack) {
      unawaited(
        reportError('Phone not unlocked (${error.runtimeType})', stack),
      );
      return false;
    }
  }

  /// Whoever has just given the password of the diary needs not say once more
  /// who they are, where that opens all there is here.
  void passwordGiven() => isOpen.value = true;

  /// Turns it on or off, and tells whether it is as wanted. Only the owner
  /// turns it off.
  Future<bool> turn({required bool on}) async {
    if (!_isKnown.value) await _looking;
    final hides = way.value != null && _book.pages.value.isNotEmpty;
    if (!on && hides && !await askForOwner()) return false;
    // Whoever turns it on has the pages before them, and keeps them.
    isOpen.value = true;
    isOn.value = on;
    unawaited(_box.write(_key, on).catchError((_) {}));
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        final leftAt = _leftAt;
        _leftAt = null;
        if (leftAt != null) {
          final away = _now().difference(leftAt);
          // The clock may have been set back.
          if (away.isNegative || away >= grace) isOpen.value = false;
          // The phone's own lock may have been changed meanwhile.
          _looking = _look();
        }
        isOutOfSight.value = false;
      case AppLifecycleState.inactive:
        isOutOfSight.value =
            defaultTargetPlatform == TargetPlatform.iOS &&
            isOn.value &&
            way.value != null;
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        _leftAt ??= _now();
    }
  }

  /// Android takes its picture of the app without a word, so it is told
  /// beforehand while there is something to hide.
  void _keepOut() {
    final stays =
        isOn.value &&
        way.value != null &&
        isOpen.value &&
        _book.pages.value.isNotEmpty;
    if (stays == _staysOut) return;
    _staysOut = stays;
    unawaited(_phone.stayOutOfRecents(stays: stays).catchError((_) {}));
  }

  bool _staysOut = false;
}
