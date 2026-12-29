import 'dart:async';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_wake_phone.dart';

void main() {
  late FakeWakePhone phone;
  late WakeWatch watch;

  final at = DateTime.utc(2026, 12, 11, 20, 20);
  final call = WakeCall(
    key: '2026-12-12:WAKE',
    rings: [at, at.add(const Duration(minutes: 5))],
    title: '데이 기상',
    text: '06:20 출발 · 07:00 시작',
    page: const WakePage(kind: WakePageKind.wake),
  );

  Future<void> start(WidgetTester tester, {DateTime? now}) async {
    phone = FakeWakePhone();
    final from = tester.binding.clock.now();
    watch = WakeWatch(
      WakePhone(),
      now: () => (now ?? at).add(tester.binding.clock.now().difference(from)),
    )..start();
    addTearDown(watch.stop);
    await tester.pump();
  }

  testWidgets('hears of what rings, and of how it goes on', (tester) async {
    await start(tester);
    expect(watch.ringing.value, isNull);

    await phone.ring(call);
    await tester.pump();
    final ringing = watch.ringing.value!;
    expect(ringing.call.title, '데이 기상');
    expect(ringing.phase, WakePhase.sounding);
    expect(ringing.at, at);
    expect(ringing.next, at.add(const Duration(minutes: 5)));

    await watch.phone.snooze();
    await tester.pump();
    expect(watch.ringing.value!.phase, WakePhase.snoozed);

    await phone.ring(call, index: 1);
    await tester.pump();
    expect(watch.ringing.value!.next, isNull);

    await watch.phone.off(call.key);
    await tester.pump();
    expect(watch.ringing.value, isNull);
  });

  testWidgets('tells what became of those before', (tester) async {
    await start(tester);
    phone.records = [
      {
        'key': '2026-12-11:WAKE',
        'title': '데이 기상',
        'at': at.millisecondsSinceEpoch,
        'rangAt': at.millisecondsSinceEpoch + 800,
        'offAt': at.millisecondsSinceEpoch + 60000,
        'isSent': true,
      },
      // Not of use to anybody.
      {'title': '데이 기상'},
    ];
    await watch.look();
    final record = watch.records.value.single;
    expect(record.at, at);
    expect(record.offAt, at.add(const Duration(minutes: 1)));
    expect(record.isSent, isTrue);
  });

  testWidgets('stops waiting some time after the last ring', (tester) async {
    await start(tester, now: at.add(const Duration(minutes: 5)));
    await phone.ring(call, index: 1);
    await tester.pump();
    phone.calls.clear();
    await tester.pump(const Duration(minutes: 9));
    expect(phone.names, isEmpty);
    // The phone is a moment behind.
    await tester.pump(const Duration(minutes: 1));
    expect(phone.names, ['ringing', 'records']);
    expect(watch.ringing.value, isNotNull);
    await phone.end(tells: false);
    await tester.pump(const Duration(seconds: 1));
    expect(phone.names, hasLength(4));
    expect(watch.ringing.value, isNull);
    await tester.pump(const Duration(hours: 1));
    expect(phone.names, hasLength(4));
  });

  testWidgets('looks again when the app comes to the front', (tester) async {
    await start(tester);
    phone.calls.clear();
    watch.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(phone.names, isEmpty);
    watch.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(phone.names, ['ringing', 'records']);
  });

  testWidgets('is done looking once it knows, whoever asked last', (
    tester,
  ) async {
    await start(tester);
    var isDone = false;
    unawaited(watch.look().then((_) => isDone = true));
    final busy = Completer<void>();
    phone.isBusy = busy.future;
    await phone.ring(call);
    await tester.pump();
    expect(isDone, isFalse);
    busy.complete();
    await tester.pump();
    expect(isDone, isTrue);
    expect(watch.ringing.value, isNotNull);

    // One that is of no use any more waits for nobody.
    final last = watch.look();
    watch.stop();
    await last;
  });

  testWidgets('hears what the phone notices', (tester) async {
    await start(tester);
    final heard = <(String, Object)>[];
    watch.phone.onSense = (kind, value) => heard.add((kind, value));
    await phone.sense('light', 42.5);
    await phone.sense('code', true);
    expect(heard, [('light', 42.5), ('code', true)]);
  });

  test('a phone without alarms of ours rings for nobody', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final phone = WakePhone();
    expect(await phone.state(), isNull);
    expect(await phone.ringing(), isNull);
    expect(await phone.records(), isEmpty);
    expect(await phone.set(const [], reports: false), isNull);
    expect(await phone.ask(), isFalse);
    expect(await phone.sense('light'), isFalse);
  });
}
