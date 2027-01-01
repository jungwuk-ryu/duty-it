import 'dart:async';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:get/get.dart';

/// Whether the app runs on this phone for the very first time, and so asks
/// what to see first. Whoever had it before is not asked, and nobody is asked
/// again once they said.
class FirstStart extends GetxService {
  FirstStart({required this._isSignedIn, this._boxOf = LocalBox.new});

  static FirstStart? get current =>
      Get.isRegistered<FirstStart>() ? Get.find<FirstStart>() : null;

  /// An iPhone still knows the account of an app that was deleted from it.
  final bool Function() _isSignedIn;
  final LocalBox Function(String name) _boxOf;
  late final _box = _boxOf(DutyRecords.boxName);
  StreamSubscription<Object?>? _roles;

  /// The question waits for its answer.
  final isAsking = false.obs;

  static const _key = 'local/firstStart';
  static const _asking = 'asking';
  static const _settled = 'settled';

  /// Every start of an earlier version left something in here.
  static const earlierBoxName = 'appInfo';

  /// Finds out whether to ask, before anything of this start is kept: all of
  /// [boxNames] are still empty then on a phone new to the app.
  ///
  /// Where one of them cannot be read, there may well be something in it. Then
  /// nobody is asked, and the next start looks again.
  Future<void> look(Iterable<String> boxNames) async {
    if (!await _box.initStorage) return;
    if (_box.read<String>(_key) case final known?) {
      isAsking.value = known == _asking;
      return;
    }
    final boxes = [
      _box,
      for (final name in {...boxNames, earlierBoxName}) _boxOf(name),
    ];
    final areOpen = await Future.wait([
      for (final box in boxes) box.initStorage,
    ]);
    if (isClosed || areOpen.contains(false)) return;
    final isNew = !_isSignedIn() && boxes.every((box) => box.keys.isEmpty);
    isAsking.value = isNew;
    // Kept while it waits too: the lists are saved soon after, and the app may
    // be closed over the question.
    _keep(isNew ? _asking : _settled);
  }

  /// A role answers it, chosen here or on another of the account's devices.
  void follow(DutyStore store) {
    void settleWithRole() {
      if (store.settings.value.role != null) settle();
    }

    unawaited(_roles?.cancel());
    _roles = store.settings.listen((_) => settleWithRole());
    settleWithRole();
  }

  /// Whatever the answer was, the question does not come again.
  void settle() {
    if (!isAsking.value) return;
    isAsking.value = false;
    _keep(_settled);
  }

  void _keep(String value) =>
      unawaited(_box.write(_key, value).catchError((_) {}));

  @override
  void onClose() {
    unawaited(_roles?.cancel());
    super.onClose();
  }
}
