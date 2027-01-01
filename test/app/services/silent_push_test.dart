import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/silent_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/duty_account.dart';

class _Sync extends GetxService implements DutySyncService {
  int runs = 0;

  @override
  Future<void> sync({bool opened = false}) async => runs++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Vault extends GetxService implements DiaryVault {
  int looks = 0;
  int locks = 0;

  @override
  Future<void> refresh() async => looks++;

  @override
  Future<void> heardOfLock() async => locks++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(Get.reset);

  test('has the app look for what it is about', () {
    final sync = Get.put<DutySyncService>(_Sync()) as _Sync;
    final api = FakeDutyApi(now: DateTime.now);
    Get.put<ApiClient>(api);
    final diary = Get.put<DiaryVault>(_Vault()) as _Vault;
    expect(SilentPush.receive({'type': 'sync'}), isTrue);
    expect((sync.runs, diary.looks, api.logins), (1, 1, 0));
    expect(SilentPush.receive({'type': 'device_signed_out'}), isTrue);
    expect((sync.runs, api.logins), (1, 1));
    expect(SilentPush.receive({'type': 'diary_locked'}), isTrue);
    expect((diary.looks, diary.locks), (1, 1));
    // For what this app does not do.
    expect(SilentPush.receive({'type': 'awake'}), isTrue);
    expect((sync.runs, diary.looks, diary.locks, api.logins), (1, 1, 1, 1));
  });

  test('leaves what is shown to others', () {
    expect(SilentPush.receive({'type': 'event_new', 'eventId': '1'}), isFalse);
    expect(SilentPush.receive(const {}), isFalse);
  });

  test('is nothing to an app that is still starting', () {
    expect(SilentPush.receive({'type': 'sync'}), isTrue);
    expect(SilentPush.receive({'type': 'device_signed_out'}), isTrue);
    expect(SilentPush.receive({'type': 'diary_locked'}), isTrue);
  });
}
