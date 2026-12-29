import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/memory_box.dart';

void main() {
  late FakeWakePhone phone;
  late DutySpaceFixture duty;
  late MemoryStorage disk;

  /// A phone at noon on December 8, 2026, whose owner needs forty minutes to
  /// the hospital.
  Future<void> open(
    String ids, {
    FakeWakePhone? on,
    bool isTurnedOn = true,
    List<DutyType> types = const [],
  }) async {
    phone = on ?? FakeWakePhone();
    duty = await DutySpaceFixture.open(
      first: '2026-12-08',
      ids: ids,
      types: types,
      wake: phone,
    );
    addTearDown(closeDutySpace);
    duty.store.saveTiming(
      commuteMinutes: 40,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    if (isTurnedOn) await duty.wake.turnOn();
  }

  setUp(() {
    disk = MemoryStorage();
    LocalBox.storageFactory = (name) =>
        name == 'dutySpace' ? disk : MemoryStorage();
  });

  Map<String, dynamic> pageOf(String key) =>
      jsonDecode(phone.alarms[key]!['page'] as String) as Map<String, dynamic>;

  test('makes no sound before somebody has asked for it', () async {
    await open('O D D', isTurnedOn: false);
    expect(duty.wake.plan.value.alarms, hasLength(2));
    expect(phone.names, isNot(contains('set')));
    expect(phone.names, isNot(contains('ask')));
  });

  test('gives the phone the alarms of the roster, as Korea has them', () async {
    await open('O D D E N N O', on: FakeWakePhone(isAllowed: null));
    expect(phone.names, contains('ask'));
    // The first day after a day off is one like any other, and the evening is
    // left to sleep in.
    expect(phone.times, [
      '12/9 05:20 +5',
      '12/10 05:20 +5',
      '12/12 19:30 +5',
      '12/13 14:00 +5',
      '12/14 14:00 +5',
    ]);
    expect(phone.alarms.keys, [
      '2026-12-09:WAKE',
      '2026-12-10:WAKE',
      '2026-12-12:NAP',
      '2026-12-12:AFTER_NIGHT',
      '2026-12-13:AFTER_NIGHT',
    ]);
    expect(duty.wake.phone.value!.set, hasLength(10));
  });

  test('says on the phone what the alarm is for', () async {
    await open('D N N O D');
    String said(String key) =>
        '${phone.alarms[key]!['title']} / ${phone.alarms[key]!['text']}';
    expect(said('2026-12-09:NAP'), '낮잠 기상 / 22:20 출발 · 23:00 시작');
    expect(said('2026-12-09:AFTER_NIGHT'), '나이트 뒤 기상 / 다음 근무 오늘 23:00 나이트');
    expect(said('2026-12-10:AFTER_NIGHT'), '나이트 뒤 기상 / 다음 근무 내일 07:00 데이');
    expect(said('2026-12-12:WAKE'), '데이 기상 / 06:20 출발 · 07:00 시작');
  });

  test('a morning after nights takes a mission, and rings once more', () async {
    await open('D N N O D');
    final alarm = phone.alarms['2026-12-12:WAKE']!;
    expect(phone.times.last, '12/12 05:20 +5 +12');
    expect(alarm['task'], '근무 고르기');
    final page = pageOf('2026-12-12:WAKE');
    expect(page['why'], '나이트 뒤 첫 데이라 단단히 깨워요');
    expect(page['mission'], 'DUTY');
    expect(
      [for (final it in page['duties'] as List) (it as Map)['id']],
      ['D', 'E', 'N', 'O'],
    );
    expect(page['asksAgain'], true);
    expect(phone.alarms['2026-12-09:NAP']!.containsKey('task'), isFalse);
  });

  test('moves with the roster', () async {
    await open('O D D');
    duty.store.setDuties({dutyDate('2026-12-09'): 'O'});
    await duty.wake.handIn();
    expect(phone.times, ['12/10 05:20 +5']);
    duty.store.saveTiming(
      commuteMinutes: 20,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    await duty.wake.handIn();
    expect(phone.times, ['12/10 05:40 +5']);
  });

  testWidgets('hands in many edits at once', (tester) async {
    await open('O D D');
    phone.calls.clear();
    for (final id in ['E', 'N', 'O', 'D']) {
      duty.store.setDuties({dutyDate('2026-12-11'): id});
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(phone.names, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(phone.names, ['state', 'set']);
    expect(phone.alarms, contains('2026-12-11:WAKE'));
    closeDutySpace();
  });

  test('leaves out one that is turned off just this once', () async {
    await open('O D D');
    final day = dutyDate('2026-12-09');
    duty.store.setAlarmSkipped(day, WakeKind.wake, true);
    await duty.wake.handIn();
    expect(phone.times, ['12/10 05:20 +5']);
    expect(duty.wake.plan.value.on(day).single.isSkipped, isTrue);
    duty.store.setAlarmSkipped(day, WakeKind.wake, false);
    await duty.wake.handIn();
    expect(phone.times, ['12/9 05:20 +5', '12/10 05:20 +5']);
  });

  test('gives it no more than the next two months', () async {
    await open(List.filled(70, 'D').join(' '));
    expect(phone.times.first, '12/8 05:20 +5');
    expect(phone.times.last, '2/7 05:20 +5');
    // The pages of the app know of all of them.
    expect(duty.wake.plan.value.alarms, hasLength(70));
  });

  test('is quiet again once it is turned off, also after a restart', () async {
    await open('O D D');
    await duty.wake.turnOff();
    expect(phone.alarms, isEmpty);
    await pumpEventQueue();
    closeDutySpace();

    phone.calls.clear();
    duty = await DutySpaceFixture.open(wake: phone);
    expect(duty.wake.isOn.value, isFalse);
    expect(phone.names, ['state']);
  });

  test('goes on ringing after a restart without being asked', () async {
    await open('O D D');
    await pumpEventQueue();
    closeDutySpace();
    phone
      ..calls.clear()
      ..alarms = {};
    duty = await DutySpaceFixture.open(wake: phone);
    expect(phone.names, ['state', 'set']);
    expect(phone.times, ['12/9 05:20 +5', '12/10 05:20 +5']);
  });

  test('a roster that cannot be read takes no alarm away', () async {
    await open('O D D');
    await pumpEventQueue();
    closeDutySpace();
    disk.isReadable = false;
    phone.calls.clear();
    duty = await DutySpaceFixture.open(wake: phone);
    await duty.wake.handIn();
    expect(phone.names, isNot(contains('set')));
    expect(phone.alarms, hasLength(2));
  });

  test('gives missions this phone is able to notice', () async {
    await open('D N N O D', on: FakeWakePhone(senses: {'light'}));
    WakeMission? mission() => duty.wake.plan.value.alarms.last.mission;
    Future<void> choose(WakeMission mission) async {
      duty.store.saveWake(WakeSettings(mission: mission));
      await duty.wake.handIn();
    }

    await choose(WakeMission.walk);
    expect(mission(), WakeMission.duty);
    await choose(WakeMission.light);
    expect(mission(), WakeMission.light);
    expect(phone.alarms['2026-12-12:WAKE']!['task'], '불 켜러 가기');

    // Looking for a thing takes a camera, and the thing.
    await choose(WakeMission.scan);
    expect(mission(), WakeMission.duty);
    phone.senses = {'light', 'code'};
    await duty.wake.handIn();
    expect(mission(), WakeMission.duty);
    duty.wake.saveCode(WakeThing.badge, 'salt.mark');
    await duty.wake.handIn();
    expect(mission(), WakeMission.scan);
    expect(phone.alarms['2026-12-12:WAKE']!['task'], '사원증 찍기');
    expect(pageOf('2026-12-12:WAKE')['code'], 'salt.mark');
  });

  test('keeps what a thing is told by on this phone alone', () async {
    await open('O D D');
    duty.wake.saveCode(WakeThing.door, 'salt.mark');
    await pumpEventQueue();
    expect(disk.saved['local/alarms'], {
      'isOn': true,
      'codes': {'DOOR': 'salt.mark'},
    });
    closeDutySpace();
    duty = await DutySpaceFixture.open(wake: phone);
    expect(duty.wake.codes, {WakeThing.door: 'salt.mark'});
  });

  test('looks again when somebody comes back from the settings', () async {
    await open('O D D', on: FakeWakePhone(isAllowed: false));
    expect(duty.wake.phone.value!.isAllowed, isFalse);
    expect(duty.wake.phone.value!.set, isEmpty);
    expect(phone.names, isNot(contains('ask')));
    phone.isAllowed = true;
    duty.wake.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(duty.wake.phone.value!.isAllowed, isTrue);
    expect(duty.wake.phone.value!.set, hasLength(4));
  });

  test('asks to show notices where the phone lets none through', () async {
    await open('O D D', isTurnedOn: false);
    var asked = 0;
    phone.told = {'notifies': false};
    final keeper = WakeKeeper(
      store: duty.store,
      watch: phone.watch,
      now: () => dutyTime('2026-12-08 03:00'),
      askForNotices: () async {
        asked++;
        return PermissionStatus.granted;
      },
    )..onInit();
    addTearDown(keeper.onClose);
    await keeper.handIn();
    await keeper.turnOn();
    expect(asked, 1);
    phone.told = {};
    await keeper.handIn();
    await keeper.ask();
    expect(asked, 1);
  });
}
