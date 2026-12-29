import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_wake_phone.dart';

void main() {
  late FakeWakePhone phone;
  late WakeSession session;
  late DateTime now;

  final at = DateTime.utc(2026, 12, 11, 20, 20);
  WakeCall call({WakeMission? mission = WakeMission.duty, String? key}) =>
      WakeCall(
        key: key ?? '2026-12-12:WAKE',
        rings: [
          at,
          at.add(const Duration(minutes: 5)),
          if (mission != null) at.add(const Duration(minutes: 12)),
        ],
        title: '데이 기상',
        text: '06:20 출발 · 07:00 시작',
        task: mission == null ? null : '근무 고르기',
        page: WakePage(
          kind: WakePageKind.wake,
          mission: mission,
          asksAgain: mission != null,
        ),
      );

  Future<void> ring(
    WidgetTester tester,
    WakeCall call, {
    int index = 0,
    WakePhase phase = WakePhase.sounding,
  }) async {
    now = call.rings[index];
    await phone.ring(call, index: index, phase: phase);
    await tester.pump();
  }

  void wakeTest(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        phone = FakeWakePhone();
        phone.watch.start();
        now = at;
        session = WakeSession(phone.watch, now: () => now);
        await tester.pump();
        await body(tester);
        session.dispose();
        phone.watch.stop();
      });

  wakeTest('a tap turns off an ordinary one', (tester) async {
    expect(session.call, isNull);
    await ring(tester, call(mission: null));
    expect(session.step, WakeStep.ring);
    expect(session.left, hasLength(1));
    phone.calls.clear();
    session.turnOff();
    expect(session.step, WakeStep.done);
    await tester.pump();
    // The page stays to be read, though nothing rings any more.
    expect(session.call, isNotNull);
    expect(session.step, WakeStep.done);
    expect(phone.calls.first.$1, 'off');
    expect(phone.calls.first.$2, {'key': '2026-12-12:WAKE'});
    session.close();
    expect(session.call, isNull);
  });

  wakeTest('five minutes more are quiet, then it rings again', (tester) async {
    await ring(tester, call());
    session.snooze();
    await tester.pump();
    expect(session.step, WakeStep.waiting);
    expect(session.hasSnoozed, isTrue);
    expect(session.next, at.add(const Duration(minutes: 5)));
    expect(session.isNextLast, isFalse);
    await ring(tester, call(), index: 1);
    expect(session.step, WakeStep.ring);
    expect(session.isNextLast, isTrue);
    await ring(tester, call(), index: 2);
    expect(session.next, isNull);
    expect(session.left, isEmpty);
  });

  wakeTest('the sound alone stops on the lock screen', (tester) async {
    await ring(tester, call(), phase: WakePhase.waiting);
    expect(session.step, WakeStep.waiting);
    expect(session.hasSnoozed, isFalse);
  });

  wakeTest('they ask for five minutes more outside the app', (tester) async {
    await ring(tester, call());
    session.begin();
    await tester.pump();
    // It falls silent before it rings again. That is no reason to stop.
    await ring(tester, call(), phase: WakePhase.waiting);
    expect(session.step, WakeStep.mission);
    expect(session.isSounding, isFalse);
    // This is.
    await ring(tester, call(), phase: WakePhase.snoozed);
    expect(session.step, WakeStep.waiting);
    expect(session.hasSnoozed, isTrue);
    expect(session.isSounding, isFalse);
    await ring(tester, call(), index: 1);
    expect(session.step, WakeStep.ring);
    expect(session.hasSnoozed, isFalse);
  });

  wakeTest('a mission is done in peace, and turns it off', (tester) async {
    await ring(tester, call());
    expect(session.progress, 0);
    session.begin();
    await tester.pump();
    expect(session.step, WakeStep.mission);
    expect(phone.names, contains('hush'));
    session.advance(.5);
    expect(session.progress, closeTo(.47, .001));
    now = now.add(const Duration(minutes: 3));
    session.win();
    expect(session.isWon, isTrue);
    expect(session.step, WakeStep.mission);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(session.step, WakeStep.done);
    expect(session.progress, 1);
    // Five minutes from now, not from when it rang.
    expect(session.asksAt, at.add(const Duration(minutes: 8)));
    final question = phone.extras['2026-12-12:WAKE:ASK']!;
    expect(question['rings'], [
      at.add(const Duration(minutes: 8)).millisecondsSinceEpoch,
    ]);
  });

  wakeTest('goes to the mission by the button on the lock screen', (
    tester,
  ) async {
    await ring(tester, call(), phase: WakePhase.hushed);
    expect(session.step, WakeStep.mission);
    // Without one, there is nothing to go to.
    session.close();
    await ring(
      tester,
      call(mission: null, key: '2026-12-13:WAKE'),
      phase: WakePhase.hushed,
    );
    expect(session.step, WakeStep.ring);
  });

  wakeTest('one that is given up asks nothing more', (tester) async {
    await ring(tester, call());
    session.askToQuit();
    expect(session.step, WakeStep.quitting);
    session.begin();
    expect(session.step, WakeStep.mission);
    session
      ..askToQuit()
      ..turnOff(quits: true);
    await tester.pump();
    expect(session.step, WakeStep.done);
    expect(session.hasQuit, isTrue);
    expect(session.asksAt, isNull);
    expect(phone.extras, isEmpty);
  });

  wakeTest('the next ring does not disturb who is at it', (tester) async {
    await ring(tester, call());
    session.begin();
    await tester.pump();
    now = at.add(const Duration(minutes: 4, seconds: 50));
    session.advance(.3);
    phone.calls.clear();
    await phone.ring(call(), index: 1);
    await tester.pump();
    expect(session.step, WakeStep.mission);
    expect(phone.names, contains('hush'));
  });

  wakeTest('but wakes who fell asleep over it, until they stir', (
    tester,
  ) async {
    await ring(tester, call());
    session.begin();
    await tester.pump();
    phone.calls.clear();
    await ring(tester, call(), index: 1);
    expect(session.step, WakeStep.mission);
    expect(phone.names, isNot(contains('hush')));
    session.touch();
    await tester.pump();
    expect(phone.names, contains('hush'));
    // Once is enough.
    phone.calls.clear();
    session.touch();
    await tester.pump();
    expect(phone.names, isNot(contains('hush')));
  });

  wakeTest('goes when it was turned off elsewhere', (tester) async {
    await ring(tester, call());
    session.begin();
    await phone.end();
    await tester.pump();
    expect(session.call, isNull);
  });

  wakeTest('another alarm takes the place of the one before', (tester) async {
    await ring(tester, call());
    session
      ..begin()
      ..win();
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    final question = WakeCall.question(call(), at);
    await ring(tester, question);
    expect(session.call!.page.kind, WakePageKind.question);
    expect(session.step, WakeStep.ring);
    expect(session.isWon, isFalse);
    expect(session.progress, 0);
  });

  testWidgets('a rehearsal tells the phone nothing', (tester) async {
    phone = FakeWakePhone();
    session = WakeSession.rehearse(call(), now: () => at);
    addTearDown(session.dispose);
    session
      ..begin()
      ..advance(1)
      ..win();
    await tester.pump(const Duration(milliseconds: 1100));
    expect(session.step, WakeStep.done);
    expect(phone.calls, isEmpty);
  });
}
