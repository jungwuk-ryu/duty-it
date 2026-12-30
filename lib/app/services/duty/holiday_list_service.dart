import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Keeps the holidays as the server lists them. The government names some of
/// them weeks ahead, long after the list in the app was written.
///
/// A server that answers is also one that keeps rosters, knows of friends and
/// signs phones in one by one, which nothing asks an older one for.
class HolidayListService extends GetxService with WidgetsBindingObserver {
  HolidayListService({
    LocalBox? box,
    this._now = DateTime.now,
    void Function()? onListed,
    void Function()? onChanged,
  }) : _box = box ?? LocalBox(DutyRecords.boxName),
       _onListed = onListed ?? _offerSync,
       _onChanged = onChanged ?? _showChange;

  final LocalBox _box;
  final DateTime Function() _now;
  final void Function() _onListed;
  final void Function() _onChanged;

  static const _key = 'local/holidays';
  static const _freshFor = Duration(days: 1);

  DateTime? _askedAt;
  bool _isAsking = false;

  static void _offerSync() {
    final auth = Get.find<AuthService>();
    if (!auth.listsDevices) {
      auth.listsDevices = true;
      unawaited(FriendService.current?.check());
      unawaited(WakeHelp.current?.check());
      unawaited(CandidacyBook.current?.check());
      unawaited(PlusService.current?.check());
      unawaited(DiaryVault.current?.check());
    }
    if (DutySyncService.current case final sync?
        when sync.status.value == DutySyncStatus.off) {
      unawaited(sync.sync(opened: true));
    }
  }

  static void _showChange() {
    DutyStore.current?.roster.refresh();
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    final saved = _box.read<Map<String, dynamic>>(_key);
    // A server that had no list may have one by now, and all that comes with
    // it. It is asked again at every start.
    if (saved == null || (saved['days'] as Map? ?? const {}).isEmpty) return;
    if (saved['at'] case final int at) {
      _askedAt = DateTime.fromMillisecondsSinceEpoch(at);
    }
    _learn({
      for (final MapEntry(key: date, value: name)
          in (saved['days'] as Map<String, dynamic>? ?? const {}).entries)
        if (AppUtils.parseIsoDate(date) case final day? when name is String)
          day: name,
    });
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(refreshIfOld());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshIfOld());
  }

  Future<void> refreshIfOld() async {
    final askedAt = _askedAt;
    if (_isAsking ||
        askedAt != null && _now().difference(askedAt).abs() < _freshFor) {
      return;
    }
    _isAsking = true;
    final result = await Get.find<ApiClient>().getHolidays();
    _isAsking = false;
    if (isClosed) return;
    switch (result) {
      case RequestSuccess(:final data) when data.isNotEmpty:
        _askedAt = _now();
        _keep(data);
        if (_learn(data)) _onChanged();
        _onListed();
      // An older server says that there is no such page, and will all day.
      case RequestFail(response: final response?)
          when const {401, 403, 404, 405}.contains(response.statusCode):
        _askedAt = _now();
        _keep(null);
      default:
        break;
    }
  }

  void _keep(Map<DateTime, String>? days) {
    final saved = _box.read<Map<String, dynamic>>(_key);
    final value = {
      'at': _askedAt!.millisecondsSinceEpoch,
      'days': days == null
          ? saved == null
                ? const <String, dynamic>{}
                : saved['days']
          : {
              for (final MapEntry(key: day, value: name) in days.entries)
                AppUtils.formatIsoDate(day): name,
            },
    };
    unawaited(_box.write(_key, value).catchError((_) {}));
  }

  /// Whether that made a difference to the days known so far.
  static bool _learn(Map<DateTime, String> days) {
    if (days.isEmpty) return false;
    final isNews = days.entries.any(
      (item) => KoreanHolidays.nameOf(item.key) != item.value,
    );
    KoreanHolidays.learn(days);
    return isNews;
  }
}
