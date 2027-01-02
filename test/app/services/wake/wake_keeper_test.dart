import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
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
      '12/9 05:20 +5 +10',
      '12/10 05:20 +5 +10',
      '12/12 19:30 +5 +10',
      '12/13 14:00 +5 +10',
      '12/14 14:00 +5 +10',
    ]);
    expect(phone.alarms.keys, [
      '2026-12-09:WAKE',
      '2026-12-10:WAKE',
      '2026-12-12:NAP',
      '2026-12-12:AFTER_NIGHT',
      '2026-12-13:AFTER_NIGHT',
    ]);
    expect(duty.wake.phone.value!.set, hasLength(15));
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
    expect(phone.times.last, '12/12 05:20 +5 +10');
    expect(alarm['task'], '근무 고르기');
    final page = pageOf('2026-12-12:WAKE');
    expect(page['why'], '나이트 뒤 첫 데이, 단단히 깨우는 날');
    expect(page['mission'], 'DUTY');
    expect(
      [for (final it in page['duties'] as List) (it as Map)['id']],
      ['D', 'E', 'N', 'O'],
    );
    expect(page['asksAgain'], true);
    expect(phone.alarms['2026-12-09:NAP']!.containsKey('task'), isFalse);
  });

  test('tells its page whether an account hears of it', () async {
    await open('O D');
    expect(pageOf('2026-12-09:WAKE'), isNot(contains('isTogether')));
    duty.wake.reports = true;
    await duty.wake.settle();
    expect(phone.reports, isTrue);
    expect(pageOf('2026-12-09:WAKE')['isTogether'], isTrue);
    duty.store.saveWake(const WakeSettings(wakesTogether: false));
    await duty.wake.settle();
    expect(pageOf('2026-12-09:WAKE'), isNot(contains('isTogether')));
  });

  test('moves with the roster', () async {
    await open('O D D');
    duty.store.setDuties({dutyDate('2026-12-09'): 'O'});
    await duty.wake.handIn();
    expect(phone.times, ['12/10 05:20 +5 +10']);
    duty.store.saveTiming(
      commuteMinutes: 20,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    await duty.wake.handIn();
    expect(phone.times, ['12/10 05:40 +5 +10']);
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
    expect(phone.times, ['12/10 05:20 +5 +10']);
    expect(duty.wake.plan.value.on(day).single.isSkipped, isTrue);
    duty.store.setAlarmSkipped(day, WakeKind.wake, false);
    await duty.wake.handIn();
    expect(phone.times, ['12/9 05:20 +5 +10', '12/10 05:20 +5 +10']);
  });

  test('gives it no more than the next two months', () async {
    await open(List.filled(70, 'D').join(' '));
    expect(phone.times.first, '12/8 05:20 +5 +10');
    expect(phone.times.last, '2/7 05:20 +5 +10');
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
    expect(phone.names.toSet(), {'state'});
  });

  test('goes on ringing after a restart without being asked', () async {
    await open('O D D');
    await pumpEventQueue();
    closeDutySpace();
    phone
      ..calls.clear()
      ..alarms = {};
    duty = await DutySpaceFixture.open(wake: phone);
    expect(phone.names.toSet(), {'state', 'set'});
    expect(phone.times, ['12/9 05:20 +5 +10', '12/10 05:20 +5 +10']);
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
      'isSettled': true,
      'codes': {'DOOR': 'salt.mark'},
    });
    closeDutySpace();
    duty = await DutySpaceFixture.open(wake: phone);
    expect(duty.wake.codes, {WakeThing.door: 'salt.mark'});
  });

  test('knows an alarm that is turned off for all of its kind', () async {
    await open('O E D');
    final evening = duty.wake.alarmOf('2026-12-09:WAKE')!;
    expect(evening.ringsAt, dutyTime('2026-12-09 10:00'));
    expect(evening.shift.type.kind, DutyKind.evening);
    expect(duty.wake.plan.value.on(evening.day), isEmpty);
    expect(phone.alarms.keys, ['2026-12-10:WAKE']);
    expect(duty.wake.alarmOf('2026-12-10:WAKE')!.shift.type.id, 'D');
    // One without a duty, and what is no key at all.
    expect(duty.wake.alarmOf('2026-12-08:WAKE'), isNull);
    expect(duty.wake.alarmOf('TEST'), isNull);
  });

  test('is offered until somebody has said what they think of it', () async {
    await open('O D D', isTurnedOn: false);
    expect(duty.wake.isSettled.value, isFalse);
    duty.wake.waveAway();
    expect(duty.wake.isSettled.value, isTrue);
    await pumpEventQueue();
    closeDutySpace();
    duty = await DutySpaceFixture.open(wake: phone);
    expect(duty.wake.isSettled.value, isTrue);
    expect(duty.wake.isOn.value, isFalse);
    expect(phone.names, isNot(contains('set')));
    // Turning it off again is an answer as well.
    await duty.wake.turnOn();
    await duty.wake.turnOff();
    expect(duty.wake.isSettled.value, isTrue);
  });

  test('is heard while it rings late or shows no page', () async {
    await open('O D D', isTurnedOn: false);
    expect(duty.wake.standing, WakeStanding.off);
    expect(duty.wake.isHeard, isFalse);
    await duty.wake.turnOn();
    expect(duty.wake.standing, WakeStanding.on);
    expect(duty.wake.isHeard, isTrue);
    expect(duty.wake.trouble, isNull);
    // This is an Android phone.
    phone.isAllowed = false;
    await duty.wake.look();
    expect(duty.wake.trouble, WakeTrouble.late);
    expect(duty.wake.isHeard, isTrue);
    phone.isAllowed = true;
    phone.told = {'notifies': false};
    await duty.wake.look();
    expect(duty.wake.trouble, WakeTrouble.unseen);
    expect(duty.wake.isHeard, isTrue);
    phone.told = {};
    phone.canRing = false;
    await duty.wake.look();
    expect(duty.wake.standing, WakeStanding.timesOnly);
    expect(duty.wake.isHeard, isFalse);
  });

  test('lets people hear one in a moment', () async {
    await open('O D D');
    final at = await duty.wake.tryOut();
    // Ten seconds after noon in Korea.
    expect(at, DateTime.utc(2026, 12, 8, 3, 0, 10));
    expect(phone.extras['TEST']!['rings'], [at!.millisecondsSinceEpoch]);
    // The others are left alone.
    expect(phone.times, ['12/9 05:20 +5 +10', '12/10 05:20 +5 +10']);

    phone
      ..isAllowed = false
      ..extras = {};
    expect(await duty.wake.tryOut(), isNull);
    expect(phone.extras, isEmpty);
  });

  test('has one ring once more for who asks, unless it has moved', () async {
    await open('O D D');
    final at = DateTime.utc(2026, 12, 8, 20, 20);
    Future<bool> ringAgain(String key, DateTime at) =>
        duty.wake.ringAgain(key, at, '김가나님이 깨우고 있어요');
    expect(await ringAgain('2026-12-09:WAKE', at), isTrue);
    final given = phone.calls.last.$2! as Map;
    expect(given['words'], '김가나님이 깨우고 있어요');
    final call = jsonDecode(given['alarm'] as String) as Map;
    expect(call['key'], '2026-12-09:WAKE');
    expect((call['rings'] as List).first, at.millisecondsSinceEpoch);

    phone.calls.clear();
    final later = at.add(const Duration(minutes: 10));
    expect(await ringAgain('2026-12-09:WAKE', later), isFalse);
    expect(await ringAgain('2026-12-11:WAKE', at), isFalse);
    expect(phone.calls, isEmpty);
  });

  test('says so where the device cannot ring', () async {
    await open('O D D', on: FakeWakePhone(canRing: false), isTurnedOn: false);
    phone.calls.clear();
    final at = DateTime.utc(2026, 12, 8, 20, 20);
    expect(await duty.wake.ringAgain('2026-12-09:WAKE', at, ''), isFalse);
    expect(phone.names, isNot(contains('again')));
  });

  test('leads to where something is done about it', () async {
    await open('O D D', isTurnedOn: false);
    for (final (fix, page) in [
      (WakeFix.exact, 'exact'),
      (WakeFix.notices, 'notices'),
      (WakeFix.leftAlone, 'battery'),
      (WakeFix.quiet, 'quiet'),
      (WakeFix.volume, 'volume'),
    ]) {
      phone.calls.clear();
      await duty.wake.mend(fix);
      expect(phone.calls.single, ('settings', page));
    }
    await duty.wake.mend(WakeFix.turnOn);
    expect(duty.wake.isOn.value, isTrue);
    expect(phone.times, ['12/9 05:20 +5 +10', '12/10 05:20 +5 +10']);
  });

  test('gives the clock of the phone one as well', () async {
    await open('O D D');
    final next = duty.wake.plan.value.after(duty.now)!;
    await duty.wake.setClock(
      next,
      next.ringsAt.add(const Duration(minutes: 5)),
    );
    expect(phone.calls.last.$1, 'clock');
    expect(phone.calls.last.$2, {'minute': 5 * 60 + 25, 'label': '데이 기상'});
    expect(duty.wake.inClock.value, '2026-12-09:WAKE');
    await pumpEventQueue();
    closeDutySpace();
    duty = await DutySpaceFixture.open(wake: phone);
    expect(duty.wake.inClock.value, '2026-12-09:WAKE');
  });

  testWidgets('looks by the camera only once it may', (tester) async {
    final told = {'asksForCamera': true};
    await open(
      'D N N O D',
      on: FakeWakePhone(senses: {'light', 'code'})..told = told,
    );
    WakeMission? mission() => duty.wake.plan.value.alarms.last.mission;
    duty.store.saveWake(const WakeSettings(mission: WakeMission.light));
    await tester.pump(const Duration(seconds: 1));
    // It is there to choose, and no morning before that is lost.
    expect(duty.wake.offered, contains(WakeMission.light));
    expect(duty.wake.offered, contains(WakeMission.scan));
    expect(mission(), WakeMission.duty);
    expect(phone.alarms['2026-12-12:WAKE']!['task'], '근무 고르기');

    phone
      ..told = {}
      ..calls.clear();
    await duty.wake.look();
    expect(mission(), WakeMission.light);
    // What the phone has is out of date now.
    await tester.pump(const Duration(seconds: 1));
    expect(phone.names, ['state', 'state', 'set']);
    expect(phone.alarms['2026-12-12:WAKE']!['task'], '불 켜러 가기');
    closeDutySpace();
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
    expect(duty.wake.phone.value!.set, hasLength(6));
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
