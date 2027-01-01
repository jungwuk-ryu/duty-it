import 'dart:async';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_mates.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/shown_text.dart';

const _day = '2026-12-09';

void main() {
  late FakeWakePhone phone;
  late WakeSession session;
  late DateTime now;
  late FakeFriendServer server;
  late FakeWakeServer waking;
  late FriendLine line;
  late FakePerson me;

  /// 05:20 of the day in Korea.
  final at = DateTime.utc(2026, 12, 8, 20, 20);

  WakeCall call({
    WakePageKind kind = WakePageKind.wake,
    bool isTogether = true,
  }) => WakeCall(
    key: '$_day:${kind.code}',
    rings: [at],
    title: '데이 기상',
    text: '06:20 출발 · 07:00 시작',
    page: WakePage(
      kind: kind,
      day: dutyDate(_day),
      leavesAt: dutyTime('$_day 06:20'),
      startsAt: dutyTime('$_day 07:00'),
      endsAt: dutyTime('$_day 15:00'),
      isTogether: isTogether,
    ),
  );

  /// A friend with the same duty, whose phone rings [at].
  FakePerson friend(String name, String at, {String ids = 'D'}) {
    final person = server.add(name)..works(_day, ids);
    server.connect(me, person);
    waking.rings(person, _day, '$_day $at');
    return person;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
  }

  /// Shows the page of [call] and has it turned off.
  Future<void> getUp(
    WidgetTester tester,
    WakeCall call, {
    Size size = const Size(390, 844),
    double textScale = 1,
    WakeLine? through,
    String button = '끄기',
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await phone.ring(call);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: WakeView(
          session: session,
          phone: phone.watch.phone,
          onClose: () {},
          onOpenRoster: () {},
          line: through ?? () async => WakeApi(line),
        ),
      ),
    );
    await tester.pump();
    expect(line.asked, isEmpty, reason: 'nobody is asked after while it rings');
    await tester.tap(find.text(button));
    await settle(tester);
  }

  void morning(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        phone = FakeWakePhone();
        phone.watch.start();
        now = dutyTime('$_day 05:21');
        session = WakeSession(
          phone.watch,
          now: () => now.subtract(const Duration(hours: 9)),
        );
        server = FakeFriendServer(now: () => now);
        waking = server.wake!;
        me = server.add('김하린')..works(_day, 'D');
        waking.rings(me, _day, '$_day 05:20');
        line = FriendLine(server, me: me);
        await body(tester);
        await tester.pumpWidget(const SizedBox());
        session.dispose();
        phone.watch.stop();
      });

  /// The phone of [person] was answered.
  void isUp(FakePerson person, String time) =>
      waking.phones[person.id]!.alarms['$_day:WAKE']!.awakeAt =
          FakeWakeServer.instantOf('$_day $time');

  Finder rowOf(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(Row)).first;

  /// What the row of [name] says beside it.
  void says(String name, String words) => expect(
    find.descendant(of: rowOf(name), matching: findText(words)),
    findsOneWidget,
    reason: '$name: $words',
  );

  final wakes = find.text('깨우기');

  Iterable<String> looks() =>
      line.asked.where((line) => line.startsWith('GET /v1/wake/mates?'));

  morning('tells who is up, and who has not answered', (tester) async {
    isUp(friend('김서연', '05:10'), '05:12');
    friend('박지우', '05:15');
    friend('최유나', '05:40');
    // Whoever has another duty sleeps on.
    friend('이다라', '05:10', ids: 'E');
    await getUp(tester, call());

    expect(line.asked, ['GET /v1/wake/mates?dutyDate=$_day']);
    says('김서연', '05:12에 일어났어요');
    says('박지우', '아직 답이 없어요');
    says('최유나', '아직 알람 전이에요');
    expect(find.text('이다라'), findsNothing);
    // Only a phone that nobody answers can be made to ring again.
    expect(find.descendant(of: rowOf('박지우'), matching: wakes), findsOneWidget);
    expect(wakes, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  morning('has a phone ring once more, and not again for a minute', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final jiwoo = friend('박지우', '05:15');
    await getUp(tester, call());

    line.holdsBack = Completer();
    tester.semantics.tap(find.semantics.byLabel('박지우님 깨우기'));
    await settle(tester);
    // One tap is enough, however long it takes.
    await tester.tap(wakes);
    line.holdsBack!.complete();
    line.holdsBack = null;
    await settle(tester);
    expect(waking.told, ['NUDGE ${jiwoo.id}']);
    says('박지우', '한 번 더 깨웠어요');
    expect(wakes, findsNothing);

    await tester.pump(const Duration(seconds: 59));
    says('박지우', '한 번 더 깨웠어요');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    says('박지우', '아직 답이 없어요');
    expect(wakes, findsOneWidget);
    handle.dispose();
  });

  morning('looks again every half minute', (tester) async {
    final jiwoo = friend('박지우', '05:15');
    await getUp(tester, call());
    await tester.tap(wakes);
    await settle(tester);
    isUp(jiwoo, '05:23');
    await tester.pump(const Duration(seconds: 29));
    says('박지우', '한 번 더 깨웠어요');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    says('박지우', '05:23에 일어났어요');
    expect(looks(), hasLength(2));
  });

  morning('asks nothing while the phone is dark', (tester) async {
    friend('박지우', '05:15');
    await getUp(tester, call());
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(minutes: 5));
    expect(looks(), hasLength(1));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(seconds: 30));
    expect(looks(), hasLength(2));
  });

  morning('says so where it could not be sent', (tester) async {
    final jiwoo = friend('박지우', '05:15');
    await getUp(tester, call());
    line.trouble = 0;
    await tester.tap(wakes);
    await settle(tester);
    says('박지우', '못 보냈어요. 다시 눌러 주세요');
    line.trouble = null;
    await tester.tap(wakes);
    await settle(tester);
    says('박지우', '한 번 더 깨웠어요');
    expect(waking.told, ['NUDGE ${jiwoo.id}']);
  });

  morning('lets those be who got up meanwhile', (tester) async {
    final jiwoo = friend('박지우', '05:15');
    await getUp(tester, call());
    isUp(jiwoo, '05:21');
    await tester.tap(wakes);
    await settle(tester);
    says('박지우', '05:21에 일어났어요');
    expect(waking.told, isEmpty);
  });

  morning('says nothing more of whoever cannot be reached', (tester) async {
    waking.unreachable.add(friend('박지우', '05:15').id);
    await getUp(tester, call());
    says('박지우', '아직 답이 없어요');
    expect(wakes, findsNothing);
  });

  morning('keeps what it knew while the line is down', (tester) async {
    friend('박지우', '05:15');
    await getUp(tester, call());
    line.trouble = 0;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(looks(), hasLength(2));
    says('박지우', '아직 답이 없어요');
  });

  morning('waits for the app, and goes on without an account', (tester) async {
    friend('박지우', '05:15');
    final app = Completer<WakeApi?>();
    var isLate = true;
    await getUp(
      tester,
      call(),
      through: () => isLate ? app.future : Future.value(WakeApi(line)),
    );
    expect(findText('일어났어요'), findsOneWidget);
    expect(find.byType(FriendFace), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    // Nobody is signed in yet.
    app.complete(null);
    isLate = false;
    await settle(tester);
    expect(find.byType(FriendFace), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    says('박지우', '아직 답이 없어요');
  });

  morning('there is nothing of it where nobody gets up together', (
    tester,
  ) async {
    friend('박지우', '05:15');
    await getUp(tester, call(isTogether: false));
    expect(findText('일어났어요'), findsOneWidget);
    expect(find.byType(WakeMates), findsNothing);
    expect(line.asked, isEmpty);
  });

  morning('they are there once more after the question', (tester) async {
    friend('박지우', '05:15');
    await getUp(tester, WakeCall.question(call(), at), button: '일어났어요');
    expect(findText('이제 그만 물어볼게요'), findsOneWidget);
    says('박지우', '아직 답이 없어요');
  });

  morning('fits a small phone with large letters', (tester) async {
    isUp(friend('김서연', '05:10'), '05:12');
    friend('황보라미애', '05:15');
    friend('최유나', '05:40');
    await getUp(tester, call(), size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(wakes);
    await tester.pump();
    await tester.tap(wakes);
    await settle(tester);
    says('황보라미애', '한 번 더 깨웠어요');
  });

  testWidgets('a rehearsal asks after nobody', (tester) async {
    phone = FakeWakePhone();
    line = FriendLine(FakeFriendServer(now: () => at));
    session = WakeSession.rehearse(call(), now: () => at);
    await tester.pumpWidget(
      MaterialApp(
        home: WakeView(
          session: session,
          phone: phone.watch.phone,
          onClose: () {},
          line: () async => WakeApi(line),
        ),
      ),
    );
    await tester.tap(find.text('끄기'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('설정으로 돌아가기'), findsOneWidget);
    expect(line.asked, isEmpty);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });
}
