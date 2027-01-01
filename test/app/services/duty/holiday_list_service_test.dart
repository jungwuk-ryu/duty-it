import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/services/duty/holiday_list_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/memory_box.dart';

class _Api extends GetxService implements ApiClient {
  RequestResult<Map<DateTime, String>> answer = RequestFail(null);
  int asked = 0;

  @override
  Future<RequestResult<Map<DateTime, String>>> getHolidays() async {
    asked++;
    return answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late MemoryStorage storage;
  late DateTime now;
  var listed = 0;
  var changed = 0;

  // A day off the government named at short notice.
  final extra = DateTime.utc(2027, 3, 2);
  final days = {DateTime.utc(2027, 1, 1): '신정', extra: '임시공휴일'};

  setUp(() {
    now = DateTime.utc(2026, 12, 28);
    listed = changed = 0;
    storage = MemoryStorage();
    api = Get.put<ApiClient>(_Api()) as _Api;
  });
  tearDown(() {
    KoreanHolidays.learn(const {});
    Get.reset();
  });

  Future<HolidayListService> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    final service = HolidayListService(
      box: box,
      now: () => now,
      onListed: () => listed++,
      onChanged: () => changed++,
    )..onInit();
    addTearDown(service.onClose);
    service.onReady();
    await pumpEventQueue();
    return service;
  }

  test('takes the list over and has it at the next start', () async {
    api.answer = RequestSuccess(days);
    await open();
    expect(KoreanHolidays.nameOf(extra), '임시공휴일');
    expect((listed, changed), (1, 1));

    KoreanHolidays.learn(const {});
    expect(KoreanHolidays.isHoliday(extra), isFalse);
    now = now.add(const Duration(hours: 5));
    await open();
    expect(KoreanHolidays.nameOf(extra), '임시공휴일');
    expect(api.asked, 1, reason: 'once a day is enough');
  });

  test('asks again a day later, and says so only for news', () async {
    api.answer = RequestSuccess(days);
    final service = await open();
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.asked, 1);
    now = now.add(const Duration(days: 1));
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.asked, 2);
    expect((listed, changed), (2, 1));
  });

  test('asks a server that had no list again at the next start', () async {
    api.answer = FakeDutyApi.fail(404, 'NOT_FOUND');
    await open();
    now = now.add(const Duration(hours: 1));
    api.answer = RequestSuccess(days);
    await open();
    expect(api.asked, 2);
    expect(listed, 1);
    expect(KoreanHolidays.nameOf(extra), '임시공휴일');
  });

  test('leaves an older server alone for a day', () async {
    api.answer = FakeDutyApi.fail(404, 'NOT_FOUND');
    final service = await open();
    await service.refreshIfOld();
    expect(api.asked, 1);
    expect((listed, changed), (0, 0));
    expect(KoreanHolidays.nameOf(DateTime.utc(2027, 1, 1)), isNotNull);
  });

  test('asks again soon where there was no answer', () async {
    final service = await open();
    api.answer = RequestSuccess(days);
    await service.refreshIfOld();
    expect(api.asked, 2);
    expect(KoreanHolidays.nameOf(extra), '임시공휴일');
  });

  test('keeps what it has through an answer without a list', () async {
    api.answer = RequestSuccess(days);
    final service = await open();
    now = now.add(const Duration(days: 2));
    api.answer = FakeDutyApi.fail(404, 'NOT_FOUND');
    await service.refreshIfOld();
    KoreanHolidays.learn(const {});
    await open();
    expect(KoreanHolidays.nameOf(extra), '임시공휴일');
  });
}
