import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:get/get.dart';

/// Whether the app asks what to see first: once of everybody who has not said
/// where they stand, be it their first start ever or the first one since an
/// update.
class FirstStart extends GetxService {
  FirstStart({this._boxOf = LocalBox.new});

  static FirstStart? get current =>
      Get.isRegistered<FirstStart>() ? Get.find<FirstStart>() : null;

  final LocalBox Function(String name) _boxOf;
  late final _box = _boxOf(DutyRecords.boxName);
  StreamSubscription<Object?>? _roles;

  /// The question waits for its answer.
  final isAsking = false.obs;

  /// Not the key of the betas before, which passed over whoever had the app.
  static const _key = 'local/saidWhatFirst';

  /// Finds out whether to ask. What cannot be read may well hold the answer:
  /// then nobody is asked, and the next start looks again.
  Future<void> look() async {
    if (!await _box.initStorage || isClosed) return;
    isAsking.value = !(_box.read<bool>(_key) ?? false) && !_hasRole;
  }

  bool get _hasRole =>
      DutySpaceSettings.fromValue(
        DutyRecords.peek(_box, DutyCollection.settings) ?? const {},
      ).role !=
      null;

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
    unawaited(_box.write(_key, true).catchError((_) {}));
  }

  @override
  void onClose() {
    unawaited(_roles?.cancel());
    super.onClose();
  }
}
