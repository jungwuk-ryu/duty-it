import 'dart:async';

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/services/auth/login_device.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/friend_phone.dart';
import '../../../helpers/memory_box.dart';

void main() {
  late FakeWakePhone phone;
  late DutySpaceFixture duty;
  late FakeDutyApi account;
  late FakeFriendServer server;
  late FakePerson me;
  late FriendLine line;
  late WakeReporter reporter;
  late MemoryStorage disk;
  late StreamController<String?> auth;

  void start() {
    reporter = Get.put(
      WakeReporter(
        store: duty.store,
        keeper: duty.wake,
        sync: duty.sync,
        api: WakeApi(line),
        isOffered: () => true,
        currentUid: () => account.uid,
        authChanges: auth.stream,
        readDevice: () async => const LoginDevice(
          key: 'aaaaaaaaaaaaaaaaaaaaaaaa',
          name: 'iPhone 17e',
          platform: 'IPHONE',
        ),
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
    );
  }

  /// A phone at noon on December 8, 2026, signed in, with the roster in the
  /// account. The alarm of a day duty is at 05:20.
  Future<void> open(
    String ids, {
    FakeWakePhone? on,
    bool isTurnedOn = true,
  }) async {
    phone = on ?? FakeWakePhone();
    phone.watch.start();
    addTearDown(phone.watch.stop);
    duty = await DutySpaceFixture.open(
      first: '2026-12-08',
      ids: ids,
      wake: phone,
      account: (now) => account = FakeDutyApi(now: now),
    );
    addTearDown(closeDutySpace);
    duty.store.saveTiming(
      commuteMinutes: 40,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    if (isTurnedOn) await duty.wake.turnOn();
    server = FakeFriendServer(now: () => duty.now);
    me = server.add('김가나');
    line = FriendLine(server, me: me);
    start();
  }

  Future<void> sync() async {
    await duty.sync.sync();
    await settle();
    await duty.wake.settle();
    await settle();
  }

  /// `WAKE 12/9 05:20`, for each alarm the account has.
  List<String> known() => [
    for (final alarm in [...?server.wake!.phones[me.id]?.alarms.values])
      '${alarm.kind} ${_words(alarm.ringsAt)}',
  ];

  List<String> asked(String start) => [
    for (final line in line.asked)
      if (line.startsWith(start)) line,
  ];

  /// It rings at 05:20 of the 9th and is turned off a minute later.
  Future<void> getUp({String at = '2026-12-09 05:21'}) async {
    final call = duty.wake.plan.value.alarms.first;
    duty.now = dutyTime(at);
    phone.records = [
      {
        'key': call.key,
        'title': call.label,
        'at': call.ringsAt.seoulInstant.millisecondsSinceEpoch,
        'rangAt': call.ringsAt.seoulInstant.millisecondsSinceEpoch,
        'offAt': FakeWakeServer.instantOf(at),
        'isSent': false,
      },
    ];
    await phone.watch.look();
    await settle();
  }

  setUp(() {
    disk = MemoryStorage();
    auth = StreamController<String?>.broadcast(sync: true);
    LocalBox.storageFactory = (name) =>
        name == 'dutySpace' ? disk : MemoryStorage();
  });

  test('tells the account what the phone rings, once both have the same '
      'roster', () async {
    await open('O D D E N N O');
    expect(line.asked, isEmpty);
    expect(phone.reports, isFalse);
    await sync();
    expect(known(), [
      'WAKE 12/9 05:20',
      'WAKE 12/10 05:20',
      'NAP 12/12 19:30',
      'AFTER_NIGHT 12/13 14:00',
      'AFTER_NIGHT 12/14 14:00',
    ]);
    expect(server.wake!.phones[me.id]!.isUpToDate, isTrue);
    expect(phone.reports, isTrue);
  });

  test('tells how the phone is doing, in no words', () async {
    await open('O D');
    phone.told = {'battery': 12, 'isCharging': false};
    await duty.wake.look();
    await sync();
    final check = server.wake!.phones[me.id]!.check!;
    expect(check['checkedAt'], server.wake!.now);
    final items = {
      for (final item in (check['items'] as List).cast<Map<String, dynamic>>())
        item['name']: item,
    };
    expect(items['BATTERY'], {
      'name': 'BATTERY',
      'ok': false,
      'value': 12,
      'max': 100,
    });
    expect(items['LIST'], {'name': 'LIST', 'ok': true});
  });

  test('rings by what was changed on another device, before the phone goes '
      'back to sleep', () async {
    await open('O D D');
    await sync();
    expect(phone.times, ['12/9 05:20 +5 +10', '12/10 05:20 +5 +10']);
    void change(String day, String duty) => account.account.sync(2, {
      'cursor': null,
      'sentAt': account.now().millisecondsSinceEpoch,
      'changes': {
        'dutyDays': [
          {
            'key': day,
            'changedAt': account.now().millisecondsSinceEpoch,
            'value': {'typeId': duty},
            'changedFields': ['typeId'],
          },
        ],
      },
    }, now: account.now().millisecondsSinceEpoch);

    duty.now = dutyTime('2026-12-08 21:00');
    change('2026-12-09', 'O');
    change('2026-12-11', 'D');
    await phone.sync();
    expect(phone.times, ['12/10 05:20 +5 +10', '12/11 05:20 +5 +10']);
    expect(known(), ['WAKE 12/10 05:20', 'WAKE 12/11 05:20']);
    expect(server.wake!.phones[me.id]!.isUpToDate, isTrue);

    // Without a line it goes to sleep all the same.
    account.trouble = FakeDutyApi.fail(503);
    await phone.sync();
    expect(phone.times, ['12/10 05:20 +5 +10', '12/11 05:20 +5 +10']);
    duty.sync.onClose();
    // Nobody is there to do so once the app has let go of the account.
    reporter.onClose();
    phone.calls.clear();
    await phone.sync();
    expect(phone.calls, isEmpty);
  });

  test('moves an alarm with the roster, and takes one back', () async {
    await open('O D D');
    await sync();
    duty.store.setDuties({dutyDate('2026-12-09'): 'O'});
    duty.store.saveTiming(
      commuteMinutes: 20,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    await sync();
    expect(known(), ['WAKE 12/10 05:40']);
  });

  test('says nothing of alarms nobody turned on here', () async {
    await open('O D D', isTurnedOn: false);
    await sync();
    expect(line.asked, isEmpty);
  });

  test('takes all of them back once they are turned off', () async {
    await open('O D D');
    await sync();
    await duty.wake.turnOff();
    await sync();
    expect(known(), isEmpty);
    expect(phone.reports, isFalse);
    line.asked.clear();
    await sync();
    expect(line.asked, isEmpty);
  });

  test('leaves them to another phone that rings by now', () async {
    await open('O D D');
    await sync();
    server.wake!.phones[me.id]!
      ..name = 'Galaxy S26'
      ..platform = 'ANDROID_PHONE';
    await duty.wake.turnOff();
    line.asked.clear();
    await sync();
    expect(line.asked, ['GET /v1/wake/alarms']);
    expect(known(), hasLength(2));
  });

  test('hands them in too where the phone may not ring', () async {
    await open('O D', on: FakeWakePhone(willAllow: false, isAllowed: null));
    await sync();
    expect(known(), ['WAKE 12/9 05:20']);
    final items = server.wake!.phones[me.id]!.check!['items'] as List;
    expect(items.cast<Map<String, dynamic>>().map((it) => it['ok']), [
      isFalse,
      ...List.filled(items.length - 1, anything),
    ]);
  });

  test('a tablet hands in none, and shows those of the phone', () async {
    await open('O D', on: FakeWakePhone()..isTablet = true, isTurnedOn: false);
    server.wake!
      ..isPhone = false
      ..rings(me, '2026-12-09', '2026-12-09 05:20');
    await sync();
    expect(line.told, isEmpty);
    expect(reporter.account.value!.phone!.name, 'iPhone 17e');
    expect(reporter.account.value!.alarms.single.key, '2026-12-09:WAKE');
  });

  test('a tablet has those from the last time without a line', () async {
    await open('O D', on: FakeWakePhone()..isTablet = true, isTurnedOn: false);
    server.wake!
      ..isPhone = false
      ..rings(me, '2026-12-08', '2026-12-08 05:20')
      ..rings(me, '2026-12-09', '2026-12-09 05:20');
    final there = server.wake!.phones[me.id]!
      ..alarms['2026-12-08:WAKE']!.awakeAt = FakeWakeServer.instantOf(
        '2026-12-08 05:22',
      )
      ..check = {
        'checkedAt': server.wake!.now,
        'items': [
          {'name': 'LEAVE', 'ok': false},
          {'name': 'BATTERY', 'ok': true, 'value': 48, 'max': 100},
        ],
      };
    await sync();
    await pumpEventQueue();
    final seen = reporter.account.value!.toValue();

    void restart() {
      Get.delete<WakeReporter>(force: true);
      duty.wake.reports = false;
      start();
    }

    line.trouble = 0;
    restart();
    expect(reporter.account.value!.toValue(), seen);
    expect(reporter.account.value!.alarms.first.awakeAt, isNotNull);
    expect(duty.wake.reports, isTrue);
    final ringer = WakeReporter.ringer!;
    expect((ringer.name, ringer.isSilent), (there.name, true));
    expect(ringer.check.headline, '1가지만 더 하면 돼요');

    // They are nobody else's business.
    account.uid = 'B';
    restart();
    expect(reporter.account.value, isNull);
    expect(WakeReporter.ringer, isNull);
    await pumpEventQueue();
    expect(disk.saved.keys, isNot(contains('local/wakeAccount')));
  });

  test('a phone turned off rings for no tablet', () async {
    await open('O D', on: FakeWakePhone()..isTablet = true, isTurnedOn: false);
    // It handed in an empty list, and was not looked over for that.
    server.wake!
      ..isPhone = false
      ..rings(me, '2026-12-09', '2026-12-09 05:20');
    server.wake!.phones[me.id]!.alarms.clear();
    await sync();
    expect(reporter.account.value!.phone!.name, 'iPhone 17e');
    expect(WakeReporter.ringer, isNull);
  });

  test('knows of a tablet once somebody wants to know', () async {
    await open('O D');
    await sync();
    // This phone rings itself.
    expect(WakeReporter.ringer, isNull);
    expect(asked('GET /v1/devices'), isEmpty);
    expect(reporter.hasTablet.value, isNull);
    await reporter.findTablet();
    expect(reporter.hasTablet.value, isFalse);
    line.devices.add(
      SignedInDevice(
        id: 2,
        name: 'iPad',
        isTablet: true,
        isCurrent: false,
        openedAt: DateTime.utc(2026, 12, 8, 9),
      ),
    );
    await reporter.findTablet();
    expect(reporter.hasTablet.value, isTrue);
    // Nobody said that it is gone.
    line
      ..devices.clear()
      ..trouble = 0;
    await reporter.findTablet();
    expect(reporter.hasTablet.value, isTrue);
    account.uid = null;
    auth.add(null);
    expect(reporter.hasTablet.value, isNull);
    line.asked.clear();
    await reporter.findTablet();
    expect(line.asked, isEmpty);
  });

  test('a tablet that rang tells that they got up', () async {
    await open('O D', on: FakeWakePhone()..isTablet = true, isTurnedOn: false);
    server.wake!
      ..isPhone = false
      ..rings(me, '2026-12-09', '2026-12-09 05:20');
    await sync();
    // It has none to ring by itself, and the account waits for an answer.
    await duty.wake.settle();
    expect(phone.alarms, isEmpty);
    expect(phone.reports, isTrue);
    await getUp(at: '2026-12-09 05:33');
    final alarm = server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!;
    expect(_words(alarm.awakeAt!), '12/9 05:33');
  });

  test('tells that they got up, and only once', () async {
    await open('O D');
    await sync();
    await getUp();
    final alarm = server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!;
    expect(_words(alarm.awakeAt!), '12/9 05:21');
    expect(phone.records.single['isSent'], isTrue);
    await sync();
    await reporter.answer();
    expect(asked('POST /v1/wake/awake'), hasLength(1));
  });

  testWidgets('tries again soon while the line is down', (tester) async {
    await open('O D');
    await sync();
    line.trouble = 0;
    await getUp();
    expect(asked('POST'), hasLength(1));
    line.trouble = null;
    await tester.pump(const Duration(seconds: 4));
    expect(asked('POST'), hasLength(1));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(asked('POST'), hasLength(2));
    expect(server.wake!.told, ['AWAKE ${me.id}']);
    closeDutySpace();
    phone.watch.stop();
  });

  test('lets go of an answer the server does not want', () async {
    await open('O D');
    await sync();
    line
      ..trouble = 409
      ..troubledAt = 'POST';
    await getUp();
    await reporter.answer();
    expect(asked('POST'), hasLength(1));
    expect(phone.records.single['isSent'], isTrue);
  });

  test('is quiet here too once they got up elsewhere', () async {
    await open('O D D');
    await sync();
    duty.now = dutyTime('2026-12-09 05:23');
    server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!.awakeAt =
        FakeWakeServer.instantOf('2026-12-09 05:22');
    phone.calls.clear();
    await reporter.look();
    expect(phone.calls.singleWhere((call) => call.$1 == 'off').$2, {
      'key': '2026-12-09:WAKE',
      'isKnown': true,
    });
  });

  test('goes on ringing for an alarm that has moved since', () async {
    await open('O D');
    await sync();
    duty.store.saveTiming(
      commuteMinutes: 20,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!.awakeAt =
        FakeWakeServer.instantOf('2026-12-09 05:22');
    await reporter.look();
    expect(phone.names, isNot(contains('off')));
  });

  test('sends an answer again when the account had another time', () async {
    await open('O D');
    await sync();
    await getUp();
    // Changed while the phone was asleep: the account hears of it late.
    duty.store.saveTiming(
      commuteMinutes: 50,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    await sync();
    expect(asked('POST'), hasLength(2));
  });

  test('leaves an older server in peace', () async {
    await open('O D');
    server.wake = null;
    await sync();
    expect(phone.reports, isFalse);
    line.asked.clear();
    await getUp();
    await sync();
    expect(line.asked, isEmpty);
  });

  test('knows after a restart that the account waits for answers', () async {
    await open('O D');
    await sync();
    await getUp();
    await pumpEventQueue();
    Get.delete<WakeReporter>(force: true);
    duty.wake.reports = false;
    line.asked.clear();
    phone.records.single['isSent'] = false;
    await phone.watch.look();
    start();
    await reporter.answer();
    expect(duty.wake.reports, isTrue);
    expect(asked('POST'), hasLength(1));
  });

  test('nobody else hears of them after another sign-in', () async {
    await open('O D');
    await sync();
    account.uid = 'B';
    line.asked.clear();
    auth.add('B');
    expect(duty.wake.reports, isFalse);
    await getUp();
    expect(line.asked, isEmpty);
  });

  testWidgets('hands in again when the phone got quiet', (tester) async {
    await open('O D');
    phone.told = {'battery': 80, 'volume': 5, 'maxVolume': 7};
    await duty.wake.look();
    await sync();
    line.asked.clear();
    phone.told = {'battery': 79, 'volume': 5, 'maxVolume': 7};
    await duty.wake.look();
    await tester.pump(const Duration(seconds: 3));
    expect(line.asked, isEmpty);
    phone.told = {'battery': 12, 'volume': 5, 'maxVolume': 7};
    await duty.wake.look();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(asked('PUT'), hasLength(1));
    closeDutySpace();
    phone.watch.stop();
  });

  test('gives the server no more than it takes', () async {
    await open(List.filled(120, 'N O').join(' '));
    await sync();
    expect(asked('PUT'), hasLength(1));
    final alarms = server.wake!.phones[me.id]!.alarms.values.toList();
    expect(alarms.length, inInclusiveRange(50, 100));
    final last = server.wake!.now + const Duration(days: 62).inMilliseconds;
    expect(alarms.every((alarm) => alarm.ringsAt <= last), isTrue);
  });

  test('an alarm turned off just once is none for the account', () async {
    await open('O D D');
    duty.store.setAlarmSkipped(dutyDate('2026-12-09'), WakeKind.wake, true);
    await sync();
    expect(known(), ['WAKE 12/10 05:20']);
  });
}

String _words(int millis) {
  final wall = DateTime.fromMillisecondsSinceEpoch(
    millis,
    isUtc: true,
  ).seoulWallTime;
  return '${DutyWords.shortDate(wall)} ${DutyWords.clockOf(wall)}';
}
