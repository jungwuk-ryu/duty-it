import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_meeting.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_duty_server.dart';
import '../../../helpers/memory_box.dart';

/// One phone with the app open.
class _Phone {
  _Phone(this.tester, {MemoryStorage? storage, Map<String, FakeDutyServer>? on})
    : storage = storage ?? MemoryStorage() {
    api.accounts.addAll(on ?? {});
  }

  final WidgetTester tester;
  final MemoryStorage storage;
  late final api = FakeDutyApi(now: now);
  final auth = StreamController<String?>.broadcast(sync: true);
  final news = <DutySyncNews>[];
  var isOffered = true;
  ServerOutage outage = const ServerOutage.offline();
  int outagesLookedUp = 0;
  late DutyStore store;
  late DutySyncService sync;

  DateTime now() => tester.binding.clock.now();

  Future<void> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    store = DutyStore(box: box, now: now)..onInit();
    sync = DutySyncService(
      store: store,
      api: api,
      isOffered: () => isOffered,
      currentUid: () => api.uid,
      authChanges: auth.stream,
      findOutage: () async {
        outagesLookedUp++;
        return outage;
      },
      now: now,
      random: Random(1),
    )..onNews = news.add;
    sync
      ..onInit()
      ..onReady();
    await tester.pump();
  }

  void signIn(String? uid) {
    api.uid = uid;
    auth.add(uid);
  }

  void put(String day, String? typeId) =>
      store.setDuties({dutyDate(day): typeId});
  String? dutyOn(String day) => store.roster.value.dayOf(dutyDate(day)).typeId;
  String? inAccount(String day) =>
      api.account.of('dutyDays')[day]?['typeId'] as String?;

  DutySyncStatus get status => sync.status.value;

  Future<void> wait(Duration time) => tester.pump(time);

  void close() => sync.onClose();
}

/// Another phone of the account changes a day.
void _elsewhere(
  FakeDutyServer server,
  String day,
  String? typeId, {
  required DateTime now,
}) => server.sync(7, {
  'cursor': null,
  'sentAt': now.millisecondsSinceEpoch,
  'changes': {
    'dutyDays': [
      {
        'key': day,
        'changedAt': now.millisecondsSinceEpoch,
        'value': {
          'typeId': typeId,
          'overtimeMinutes': null,
          'mealSkipped': false,
          'wishedOff': false,
          'callOuts': <dynamic>[],
        },
        'changedFields': ['typeId'],
      },
    ],
  },
}, now: now.millisecondsSinceEpoch);

const _aSecond = Duration(seconds: 1);

void main() {
  testWidgets('saves each edit in the account a moment later', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    expect(phone.status, DutySyncStatus.saved);
    expect(phone.api.requests.single['opened'], isTrue);

    phone.put('2026-12-01', 'D');
    expect(phone.status, DutySyncStatus.saving);
    await phone.wait(const Duration(milliseconds: 600));
    phone.put('2026-12-02', 'E');
    await phone.wait(const Duration(milliseconds: 600));
    expect(phone.api.requests, hasLength(1));
    await phone.wait(_aSecond);
    // One request for both strokes.
    expect(phone.api.requests, hasLength(2));
    expect(phone.api.requests.last['opened'], isFalse);
    expect(phone.inAccount('2026-12-01'), 'D');
    expect(phone.inAccount('2026-12-02'), 'E');
    expect(phone.status, DutySyncStatus.saved);
    phone.close();
  });

  testWidgets('says nothing about saving where the server keeps no rosters', (
    tester,
  ) async {
    final phone = _Phone(tester)..isOffered = false;
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 5);
    expect(phone.status, DutySyncStatus.off);
    expect(phone.api.requests, isEmpty);
    phone.close();

    for (final (status, code) in const [
      (404, 'NOT_FOUND'),
      (405, 'METHOD_NOT_ALLOWED'),
      (409, 'CONFLICT'),
    ]) {
      final older = _Phone(tester)
        ..api.trouble = FakeDutyApi.fail(status, code);
      await older.open();
      expect(older.status, DutySyncStatus.off);
      older.put('2026-12-01', 'D');
      await older.wait(const Duration(minutes: 10));
      expect(older.api.requests, hasLength(1));
      expect(older.dutyOn('2026-12-01'), 'D');
      older.close();
    }
  });

  testWidgets('asks anew after a while, as it may keep rosters by now', (
    tester,
  ) async {
    final phone = _Phone(tester)..api.trouble = FakeDutyApi.fail(404);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(const Duration(minutes: 9));
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    expect(phone.api.requests, hasLength(1));

    phone.api.trouble = null;
    await phone.wait(const Duration(minutes: 1));
    expect(phone.status, DutySyncStatus.off);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    expect(phone.status, DutySyncStatus.saved);
    expect(phone.inAccount('2026-12-01'), 'D');
    phone.close();
  });

  testWidgets('tries again where two phones got in each other\'s way', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.api.trouble = FakeDutyApi.fail(409, 'DATA_INTEGRITY_VIOLATION');
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond);
    expect(phone.status, DutySyncStatus.waiting);
    phone.api.trouble = null;
    await phone.wait(_aSecond * 3);
    expect(phone.status, DutySyncStatus.saved);
    expect(phone.inAccount('2026-12-01'), 'D');
    phone.close();
  });

  testWidgets('signs in as a device before it asks', (tester) async {
    final phone = _Phone(tester)..api.isSignedInAsDevice = false;
    await phone.open();
    expect(phone.api.logins, 1);
    expect(phone.status, DutySyncStatus.saved);
    phone.close();

    final older = _Phone(tester)
      ..api.isSignedInAsDevice = false
      ..api.knowsDevices = false;
    await older.open();
    expect(older.status, DutySyncStatus.off);
    expect(older.api.requests, isEmpty);
    older.close();
  });

  testWidgets('keeps the roster on the phone until someone signs in', (
    tester,
  ) async {
    final phone = _Phone(tester)..api.uid = null;
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    expect(phone.status, DutySyncStatus.phoneOnly);
    expect(phone.api.requests, isEmpty);

    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(phone.status, DutySyncStatus.saved);
    expect(phone.inAccount('2026-12-01'), 'D');
    expect(phone.news, isEmpty);

    // Signing out leaves it on the phone, and it goes on from there.
    phone.signIn(null);
    await phone.wait(Duration.zero);
    expect(phone.status, DutySyncStatus.phoneOnly);
    phone.put('2026-12-01', 'N');
    _elsewhere(phone.api.accounts['A']!, '2026-12-02', 'E', now: phone.now());
    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(phone.inAccount('2026-12-01'), 'N');
    expect(phone.dutyOn('2026-12-02'), 'E');
    phone.close();
  });

  testWidgets('brings the roster to a new phone and says so', (tester) async {
    final server = FakeDutyServer();
    _elsewhere(server, '2026-12-01', 'D', now: tester.binding.clock.now());
    final phone = _Phone(tester, on: {'A': server});
    await phone.open();
    expect(phone.dutyOn('2026-12-01'), 'D');
    expect(phone.news.single, isA<DutyRosterArrived>());
    expect(phone.status, DutySyncStatus.saved);
    phone.close();
  });

  testWidgets('says nothing of the kind if the phone could not be read', (
    tester,
  ) async {
    final server = FakeDutyServer();
    _elsewhere(server, '2026-12-01', 'D', now: tester.binding.clock.now());
    final phone = _Phone(
      tester,
      storage: MemoryStorage()..isReadable = false,
      on: {'A': server},
    );
    await phone.open();
    expect(phone.dutyOn('2026-12-01'), 'D');
    expect(phone.news, isEmpty);
    phone.close();
  });

  testWidgets('takes in what other phones did', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);

    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    // Looked at a moment ago.
    expect(phone.api.requests, hasLength(2));

    await phone.wait(_aSecond * 30);
    _elsewhere(phone.api.account, '2026-12-01', 'N', now: phone.now());
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    expect(phone.dutyOn('2026-12-01'), 'N');
    expect(phone.api.requests.last['opened'], isTrue);
    expect(phone.news, isEmpty);
    phone.close();
  });

  testWidgets('tells of an edit that gave way to a later one', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.api.trouble = FakeDutyApi.fail(503);
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    _elsewhere(phone.api.account, '2026-12-01', 'N', now: phone.now());
    phone.api.trouble = null;
    await phone.wait(_aSecond * 10);
    expect(phone.dutyOn('2026-12-01'), 'N');
    final edits = (phone.news.single as DutyEditsOverruled).edits;
    expect(edits.single.key, '2026-12-01');
    expect(edits.single.mine!['typeId'], 'D');
    phone.close();
  });

  testWidgets('sends the last strokes before the app sleeps', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.paused);
    await phone.wait(Duration.zero);
    expect(phone.inAccount('2026-12-01'), 'D');
    phone.close();
  });

  group('while the server is silent', () {
    testWidgets('waits, says why and tells when it is back', (tester) async {
      final phone = _Phone(tester)
        ..outage = const ServerOutage.server(title: '서버 점검');
      await phone.open();
      phone.api.trouble = FakeDutyApi.fail(503);
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      expect(phone.status, DutySyncStatus.waiting);
      expect(phone.sync.unsent.value, 1);
      // One lost answer happens.
      expect(phone.sync.outage.value, isNull);

      await phone.wait(_aSecond * 4);
      await phone.wait(Duration.zero);
      expect(phone.sync.outage.value?.title, '서버 점검');
      phone
        ..put('2026-12-02', 'E')
        ..put('2026-12-03', 'N');
      expect(phone.sync.unsent.value, 3);
      final asked = phone.api.requests.length;
      await phone.wait(_aSecond * 10);
      expect(phone.api.requests, hasLength(asked));

      phone.api.trouble = null;
      await phone.wait(_aSecond * 30);
      expect(phone.status, DutySyncStatus.saved);
      expect(phone.sync.outage.value, isNull);
      expect(phone.inAccount('2026-12-03'), 'N');
      expect((phone.news.single as DutyReconnected).sent, 3);
      phone.close();
    });

    testWidgets('asks less and less often', (tester) async {
      final phone = _Phone(tester)..api.trouble = FakeDutyApi.fail(0);
      await phone.open();
      await phone.wait(_aSecond * 3);
      expect(phone.api.requests, hasLength(2));
      var last = phone.api.requests.length;
      for (final (minutes, most) in [(1, 3), (5, 5), (60, 26)]) {
        await phone.wait(Duration(minutes: minutes));
        for (var minute = 0; minute < minutes; minute++) {
          await phone.wait(const Duration(minutes: 1));
        }
        final asked = phone.api.requests.length - last;
        expect(asked, greaterThan(0));
        expect(asked, lessThanOrEqualTo(most + minutes ~/ 2));
        last = phone.api.requests.length;
      }
      // The first one to get through still tells that the app was opened.
      phone.api.trouble = null;
      await phone.wait(const Duration(minutes: 5));
      expect(phone.api.requests.last['opened'], isTrue);
      phone.close();
    });

    testWidgets('does not take a refused request for an outage', (
      tester,
    ) async {
      final phone = _Phone(tester);
      await phone.open();
      phone.api.trouble = FakeDutyApi.fail(400);
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      expect(phone.status, DutySyncStatus.waiting);
      await phone.wait(const Duration(minutes: 10));
      expect(phone.api.requests, hasLength(2));
      expect(phone.outagesLookedUp, 0);
      expect(phone.sync.outage.value, isNull);
      phone.close();
    });
  });

  testWidgets('leaves everything as it is when the sign-in is over', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    phone.api.trouble = FakeDutyApi.fail(401, 'DEVICE_SIGNED_OUT');
    await phone.wait(_aSecond * 2);
    await phone.wait(const Duration(minutes: 10));
    expect(phone.api.requests, hasLength(2));
    expect(phone.dutyOn('2026-12-01'), 'D');
    expect(phone.sync.unsent.value, 1);
    expect(phone.outagesLookedUp, 0);
    phone.close();
  });

  testWidgets('drops an answer meant for the account before', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    _elsewhere(phone.api.account, '2026-12-05', 'N', now: phone.now());
    final held = phone.api.holdsBack = Completer();
    unawaited(phone.sync.sync());
    await phone.wait(Duration.zero);
    phone.signIn(null);
    held.complete();
    await phone.wait(Duration.zero);
    expect(phone.dutyOn('2026-12-05'), isNull);
    expect(phone.status, DutySyncStatus.phoneOnly);
    phone.close();
  });

  group('two rosters', () {
    Future<_Phone> undecided(WidgetTester tester) async {
      final server = FakeDutyServer();
      _elsewhere(server, '2026-12-01', 'D', now: tester.binding.clock.now());
      _elsewhere(server, '2026-12-02', 'E', now: tester.binding.clock.now());
      final phone = _Phone(tester, on: {'A': server})..api.uid = null;
      await phone.open();
      phone
        ..put('2026-12-02', 'O')
        ..put('2026-12-03', 'N')
        ..signIn('A');
      await phone.wait(Duration.zero);
      expect(phone.status, DutySyncStatus.undecided);
      expect(phone.news.single, isA<DutyTwoRosters>());
      return phone;
    }

    testWidgets('stay apart until the person says', (tester) async {
      final phone = await undecided(tester);
      phone.put('2026-12-04', 'D');
      await phone.wait(_aSecond * 3);
      expect(phone.dutyOn('2026-12-01'), isNull);
      expect(phone.inAccount('2026-12-03'), isNull);
      expect(phone.api.requests, hasLength(1));

      // Opened again, it is not told a second time.
      await phone.wait(_aSecond * 30);
      phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await phone.wait(Duration.zero);
      expect(phone.api.requests, hasLength(2));
      expect(phone.news, hasLength(1));
      phone.close();
    });

    testWidgets('become one, which can be taken back for a while', (
      tester,
    ) async {
      final phone = await undecided(tester);
      await phone.sync.merge(DutyMerge.both);
      expect(phone.status, DutySyncStatus.saving);
      expect(phone.dutyOn('2026-12-01'), 'D');
      expect(phone.dutyOn('2026-12-02'), 'O');
      expect(phone.sync.sendNow(), isNull, reason: 'it can be taken back');
      await phone.wait(_aSecond * 3);
      expect(phone.inAccount('2026-12-02'), 'E');

      await phone.sync.undoMerge();
      expect(phone.status, DutySyncStatus.undecided);
      expect(phone.dutyOn('2026-12-01'), isNull);
      expect(phone.dutyOn('2026-12-03'), 'N');
      await phone.wait(_aSecond * 10);
      expect(phone.inAccount('2026-12-03'), isNull);

      await phone.sync.merge(DutyMerge.both);
      await phone.wait(DutySyncService.undoTime + _aSecond);
      expect(phone.status, DutySyncStatus.saved);
      expect(phone.inAccount('2026-12-02'), 'O');
      expect(phone.inAccount('2026-12-03'), 'N');
      await phone.sync.undoMerge();
      expect(phone.dutyOn('2026-12-01'), 'D');
      phone.close();
    });

    testWidgets('are not asked about again by an answer that was on its way', (
      tester,
    ) async {
      final phone = await undecided(tester);
      final answer = phone.api.holdsBack = Completer();
      await phone.wait(_aSecond * 30);
      // Left and opened again twice, before the account has said a word.
      for (var i = 0; i < 2; i++) {
        phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await phone.wait(Duration.zero);
      }
      await phone.sync.merge(DutyMerge.both);
      phone.api.holdsBack = null;
      answer.complete();
      await phone.wait(_aSecond);
      expect(phone.sync.meeting.value, isNull);
      expect(phone.news, hasLength(1));
      expect(phone.inAccount('2026-12-02'), 'E', reason: 'it can be undone');
      await phone.wait(DutySyncService.undoTime);
      expect(phone.inAccount('2026-12-02'), 'O');
      expect(phone.status, DutySyncStatus.saved);
      phone.close();
    });

    testWidgets('are sent even if the app is closed right after', (
      tester,
    ) async {
      final phone = await undecided(tester);
      await phone.sync.merge(DutyMerge.phone);
      phone.close();
      final again = _Phone(
        tester,
        storage: phone.storage,
        on: phone.api.accounts,
      );
      await again.open();
      expect(again.status, DutySyncStatus.saved);
      expect(again.inAccount('2026-12-01'), isNull);
      expect(again.inAccount('2026-12-02'), 'O');
      again.close();
    });
  });

  testWidgets("asks before another account's roster goes along", (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    phone.signIn('B');
    await phone.wait(Duration.zero);
    expect(phone.status, DutySyncStatus.undecided);
    expect(phone.sync.meeting.value!.wasElsewhere, isTrue);
    expect(phone.sync.meeting.value!.isAccountEmpty, isTrue);
    expect(phone.api.account.of('dutyDays'), isEmpty);

    await phone.sync.merge(DutyMerge.account);
    await phone.wait(DutySyncService.undoTime + _aSecond);
    expect(phone.dutyOn('2026-12-01'), isNull);
    expect(phone.status, DutySyncStatus.saved);

    // The first account still has its own.
    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(phone.dutyOn('2026-12-01'), 'D');
    phone.close();
  });

  group('a roster made while no server kept any', () {
    /// Signed in as A, with the server as it is before it is renewed.
    Future<_Phone> before(WidgetTester tester) async {
      final phone = _Phone(tester)..isOffered = false;
      await phone.open();
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      expect(phone.api.requests, isEmpty);
      return phone;
    }

    testWidgets('goes to the account it was made with', (tester) async {
      final phone = await before(tester);
      phone.close();
      final again = _Phone(tester, storage: phone.storage);
      await again.open();
      expect(again.status, DutySyncStatus.saved);
      expect(again.inAccount('2026-12-01'), 'D');
      again.close();
    });

    testWidgets('goes to no other without a question', (tester) async {
      final phone = await before(tester);
      phone.signIn(null);
      await phone.wait(Duration.zero);
      phone.signIn('B');
      await phone.wait(Duration.zero);
      phone.close();

      final renewed = _Phone(tester, storage: phone.storage)..api.uid = 'B';
      await renewed.open();
      expect(renewed.status, DutySyncStatus.undecided);
      expect(renewed.sync.meeting.value!.wasElsewhere, isTrue);
      expect(renewed.api.account.of('dutyDays'), isEmpty);
      renewed.close();

      // Whoever made it is asked nothing.
      final back = _Phone(tester, storage: phone.storage);
      await back.open();
      expect(back.status, DutySyncStatus.saved);
      expect(back.inAccount('2026-12-01'), 'D');
      back.close();
    });

    testWidgets('and gone on with by another belongs to neither alone', (
      tester,
    ) async {
      final phone = await before(tester);
      phone.signIn('B');
      await phone.wait(Duration.zero);
      phone.put('2026-12-02', 'E');
      await phone.wait(_aSecond * 2);
      phone.close();
      for (final uid in ['A', 'B']) {
        final renewed = _Phone(tester, storage: phone.storage)..api.uid = uid;
        await renewed.open();
        expect(renewed.status, DutySyncStatus.undecided, reason: uid);
        renewed.close();
      }
    });

    testWidgets('by a guest is of whoever signs in', (tester) async {
      final phone = _Phone(tester)
        ..isOffered = false
        ..api.uid = null;
      await phone.open();
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      phone.signIn('B');
      await phone.wait(Duration.zero);
      phone.close();
      final renewed = _Phone(tester, storage: phone.storage)..api.uid = 'B';
      await renewed.open();
      expect(renewed.status, DutySyncStatus.saved);
      expect(renewed.inAccount('2026-12-01'), 'D');
      renewed.close();
      // And of nobody who comes after them.
      final next = _Phone(tester, storage: phone.storage)
        ..isOffered = false
        ..api.uid = 'C';
      await next.open();
      expect(next.store.records.isAnothers('C'), isTrue);
      next.close();
    });

    testWidgets('by a guest is only of the first who signs in', (tester) async {
      final phone = _Phone(tester)
        ..isOffered = false
        ..api.uid = null;
      await phone.open();
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      for (final uid in ['A', null, 'B']) {
        phone.signIn(uid);
        await phone.wait(Duration.zero);
      }
      expect(phone.store.records.isAnothers('A'), isFalse);
      expect(phone.store.records.isAnothers('B'), isTrue);
      phone.close();
    });

    testWidgets('is noted as soon as the app starts with somebody signed in', (
      tester,
    ) async {
      final phone = _Phone(tester)
        ..isOffered = false
        ..api.uid = null;
      await phone.open();
      phone.put('2026-12-01', 'D');
      await phone.wait(_aSecond * 2);
      phone.close();
      final again = _Phone(tester, storage: phone.storage)..isOffered = false;
      await again.open();
      expect(again.store.records.isAnothers('B'), isTrue);
      again.close();
    });

    for (final wasCleared in [false, true]) {
      testWidgets('that came to nothing leaves nothing to ask, '
          '${wasCleared ? 'cleared' : 'only set up'}', (tester) async {
        final phone = _Phone(tester)..isOffered = false;
        await phone.open();
        phone.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
        if (wasCleared) {
          phone
            ..put('2026-12-01', 'D')
            ..put('2026-12-01', null);
        }
        await phone.wait(_aSecond * 2);
        phone.signIn('B');
        await phone.wait(Duration.zero);
        phone.put('2026-12-02', 'E');
        await phone.wait(_aSecond * 2);
        phone.close();
        final renewed = _Phone(tester, storage: phone.storage)..api.uid = 'B';
        await renewed.open();
        expect(renewed.status, DutySyncStatus.saved);
        expect(renewed.inAccount('2026-12-02'), 'E');
        expect(renewed.news, isEmpty);
        renewed.close();
      });
    }
  });

  testWidgets('what was said while the account was answering counts', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    phone.signIn('B');
    await phone.wait(Duration.zero);
    expect(phone.news, hasLength(1));

    // Back in the app, it asks the account once more, which takes its time.
    final answer = phone.api.holdsBack = Completer();
    await phone.wait(_aSecond * 30);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    await phone.sync.merge(DutyMerge.phone);
    phone.api.holdsBack = null;
    answer.complete();
    await phone.wait(_aSecond);
    expect(phone.sync.meeting.value, isNull);
    expect(phone.news, hasLength(1));
    expect(phone.inAccount('2026-12-01'), isNull, reason: 'it can be undone');

    await phone.wait(DutySyncService.undoTime);
    expect(phone.inAccount('2026-12-01'), 'D');
    expect(phone.status, DutySyncStatus.saved);
    phone.close();
  });

  testWidgets('what was taken back while the account was answering is asked', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    phone.signIn('B');
    await phone.wait(Duration.zero);
    final answer = phone.api.holdsBack = Completer();
    await phone.wait(_aSecond * 30);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await phone.wait(Duration.zero);
    await phone.sync.merge(DutyMerge.account);
    expect(phone.dutyOn('2026-12-01'), isNull);
    await phone.sync.undoMerge();
    phone.api.holdsBack = null;
    answer.complete();
    await phone.wait(DutySyncService.undoTime + _aSecond);
    expect(phone.dutyOn('2026-12-01'), 'D');
    expect(phone.status, DutySyncStatus.undecided);
    expect(phone.api.account.of('dutyDays'), isEmpty);
    phone.close();
  });

  testWidgets('sends what is left when signing out', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.sync.finish();
    expect(phone.inAccount('2026-12-01'), 'D');

    phone.put('2026-12-02', 'E');
    phone.api.holdsBack = Completer();
    var finished = false;
    unawaited(phone.sync.finish().then((_) => finished = true));
    await phone.wait(_aSecond * 2);
    expect(finished, isFalse);
    await phone.wait(_aSecond * 2);
    expect(finished, isTrue);
    expect(phone.store.records.unsentCount, 1);
    phone.close();
  });

  testWidgets('sends at once what the account is about to be asked of', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    expect(phone.sync.sendNow(), isNull, reason: 'nothing to wait for');

    phone.put('2026-12-01', 'D');
    await phone.sync.sendNow();
    expect(phone.inAccount('2026-12-01'), 'D');

    // It is not waited for forever.
    phone.put('2026-12-02', 'E');
    phone.api.holdsBack = Completer();
    var isOver = false;
    unawaited(phone.sync.sendNow()!.then((_) => isOver = true));
    await phone.wait(_aSecond * 2);
    expect(isOver, isFalse);
    await phone.wait(_aSecond * 2);
    expect(isOver, isTrue);
    expect(phone.store.records.unsentCount, 1);

    phone.signIn(null);
    await phone.wait(Duration.zero);
    expect(phone.sync.sendNow(), isNull, reason: 'there is no account');
    phone.close();
  });

  testWidgets('starts over with an account that was deleted', (tester) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    await phone.sync.forgetAccount();
    phone.api.accounts['A'] = FakeDutyServer();
    phone.signIn(null);
    await phone.wait(Duration.zero);
    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(phone.inAccount('2026-12-01'), 'D');
    expect(
      phone.store.records.find(DutyCollection.days, '2026-12-01'),
      isNotNull,
    );
    phone.close();
  });

  testWidgets('asks before the next account gets what a deleted one had', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.open();
    phone.put('2026-12-01', 'D');
    await phone.wait(_aSecond * 2);
    await phone.sync.forgetAccount();
    phone.signIn(null);
    await phone.wait(Duration.zero);
    phone.signIn('C');
    await phone.wait(Duration.zero);
    expect(phone.status, DutySyncStatus.undecided);
    // Nobody else has it any more.
    expect(phone.sync.meeting.value!.onlyOnPhone, 1);
    await phone.sync.merge(DutyMerge.phone);
    await phone.wait(DutySyncService.undoTime + _aSecond);
    expect(phone.inAccount('2026-12-01'), 'D');
    phone.close();
  });
}
