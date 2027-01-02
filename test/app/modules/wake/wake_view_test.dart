import 'dart:ui' show Tristate;

import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late FakeWakePhone phone;
  late WakeSession session;
  late DateTime now;
  late List<String> gone;

  // 05:20 on December 12 in Korea.
  final at = DateTime.utc(2026, 12, 11, 20, 20);

  WakeCall call({
    WakeMission? mission,
    WakePageKind kind = WakePageKind.wake,
    WakeThing thing = WakeThing.badge,
    bool asksAgain = false,
    bool knowsLeaving = true,
    bool hasDuties = true,
  }) {
    final isAfterNight = kind == WakePageKind.afterNight;
    return WakeCall(
      key: '2026-12-12:${kind.code}',
      rings: [
        at,
        at.add(const Duration(minutes: 5)),
        if (mission != null) at.add(const Duration(minutes: 12)),
      ],
      title: '데이 기상',
      text: '06:20 출발 · 07:00 시작',
      page: WakePage(
        kind: kind,
        day: DateTime.utc(2026, 12, 12),
        leavesAt: isAfterNight || !knowsLeaving
            ? null
            : DateTime.utc(2026, 12, 12, 6, 20),
        startsAt: isAfterNight ? null : DateTime.utc(2026, 12, 12, 7),
        endsAt: DateTime.utc(2026, 12, 12, 15),
        why: mission == null ? null : '나이트 뒤 첫 데이라 단단히 깨워요',
        mission: mission,
        thing: thing,
        duties: [
          if (mission != null && hasDuties)
            for (final id in const ['D', 'E', 'N', 'O'])
              DutyType.builtInById[id]!,
        ],
        asksAgain: asksAgain,
      ),
    );
  }

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool canOpenRoster = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
          onClose: () => gone.add('close'),
          onOpenRoster: canOpenRoster ? () => gone.add('roster') : null,
        ),
      ),
    );
    await tester.pump();
  }

  void wakeTest(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    TargetPlatform platform = TargetPlatform.android,
  }) => testWidgets(name, (tester) async {
    phone = FakeWakePhone();
    phone.watch.start();
    now = at;
    gone = [];
    session = WakeSession(phone.watch, now: () => now);
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    phone.watch.stop();
  }, variant: TargetPlatformVariant.only(platform));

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

  Finder button(String label) => find.widgetWithText(WakeButton, label);

  /// The card has its new size a moment later.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 5));
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.textContaining(label, findRichText: true).last);
    await settle(tester);
  }

  group('without a mission', () {
    wakeTest('one tap turns it off', (tester) async {
      await ring(tester, call());
      await show(tester);
      expect(find.text('데이 기상 · 12월 12일 (토)'), findsOneWidget);
      // Whatever clock the phone goes by, a duty is of Korea.
      expect(find.text('05:20'), findsOneWidget);
      expect(find.text('06:20 출발 · 07:00 시작'), findsOneWidget);
      expect(findText('예비 알람은 05:25에 있어요'), findsOneWidget);
      expect(find.text('그냥 끄기'), findsNothing);
      await tap(tester, '끄기');
      expect(phone.names, contains('off'));
      expect(findText('일어났어요'), findsOneWidget);
      expect(findText('예비 알람도 같이 껐어요.'), findsOneWidget);
      expect(find.text('좋은 아침이에요'), findsOneWidget);
      for (final time in ['06:20', '07:00', '15:00']) {
        expect(find.text(time), findsOneWidget);
      }
      await tap(tester, '근무표 보기');
      expect(gone, ['roster']);
      await tap(tester, '닫기');
      expect(gone, ['roster', 'close']);
    });

    wakeTest('the last one says that it is', (tester) async {
      await ring(tester, call(), index: 1);
      await show(tester);
      expect(findText('이번이 마지막 알람이에요'), findsOneWidget);
      expect(find.textContaining('분만 더', findRichText: true), findsNothing);
      await tap(tester, '끄기');
      expect(findTextContaining('예비 알람'), findsNothing);
    });

    wakeTest('some minutes more are quiet', (tester) async {
      await ring(tester, call());
      await show(tester);
      await tap(tester, '5분만 더');
      expect(phone.names, contains('snooze'));
      expect(findText('조금만 더 쉬어요'), findsOneWidget);
      expect(findText('05:25에 다시 울려요. 그다음은 없어요.'), findsOneWidget);
      expect(find.text('05:25에 다시'), findsOneWidget);
      await tap(tester, '지금 일어나기');
      expect(findText('일어났어요'), findsOneWidget);
    });

    wakeTest('without the way to work only the start is told', (tester) async {
      await ring(tester, call(knowsLeaving: false));
      await show(tester);
      await tap(tester, '끄기');
      expect(find.text('출발'), findsNothing);
      expect(find.text('시작'), findsOneWidget);
    });

    wakeTest('after a night there is nowhere to go', (tester) async {
      await ring(tester, call(kind: WakePageKind.afterNight));
      await show(tester);
      await tap(tester, '끄기');
      expect(find.text('푹 잤어요'), findsOneWidget);
      expect(find.byType(WakeTimes), findsNothing);
    });

    wakeTest('a nap tells when to leave', (tester) async {
      await ring(tester, call(kind: WakePageKind.nap));
      await show(tester);
      expect(findText('씻고 06:20에 나가면 돼요'), findsOneWidget);
      await tap(tester, '끄기');
      expect(find.text('잘 잤어요'), findsOneWidget);
    });
  });

  group('the way out', () {
    wakeTest('is always there, and asks once', (tester) async {
      await ring(tester, call(mission: WakeMission.duty, asksAgain: true));
      await show(tester);
      await tap(tester, '그냥 끄기');
      expect(phone.names, isNot(contains('off')));
      expect(findText('미션 없이 끌까요?'), findsOneWidget);
      expect(findText('예비 알람 05:25, 05:32도 같이 꺼져요.'), findsOneWidget);
      await tap(tester, '그냥 끄기');
      expect(phone.names, contains('off'));
      expect(phone.extras, isEmpty);
      expect(findText('알람을 껐어요'), findsOneWidget);
      expect(findTextContaining('물어볼게요'), findsNothing);
      expect(find.text('좋은 아침이에요'), findsNothing);
    });

    wakeTest('leads back to the mission as well', (tester) async {
      await ring(tester, call(mission: WakeMission.duty));
      await show(tester);
      await tap(tester, '그냥 끄기');
      await tap(tester, '계속 깨워 주세요');
      expect(findText('오늘은 어떤 날이에요?'), findsOneWidget);
      expect(find.text('그냥 끄기'), findsOneWidget);
    });
  });

  group('the duty of the day', () {
    wakeTest('turns it off, and it asks once more later', (tester) async {
      await ring(tester, call(mission: WakeMission.duty, asksAgain: true));
      await show(tester);
      expect(findText('오늘 근무를 고르면 꺼져요'), findsOneWidget);
      expect(findText('나이트 뒤 첫 데이라 단단히 깨워요'), findsOneWidget);
      await tap(tester, '근무 고르기');
      expect(phone.names, contains('hush'));
      expect(find.text('데이 기상 · 소리는 줄였어요'), findsOneWidget);
      expect(find.byType(DutyTile), findsNWidgets(4));
      expect(findText('12월 12일 (토)'), findsOneWidget);
      await tap(tester, '데이');
      expect(findText('됐어요'), findsOneWidget);
      expect(phone.names, isNot(contains('off')));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(phone.names, contains('off'));
      expect(phone.extras.keys, ['2026-12-12:WAKE:ASK']);
      expect(findText('예비 알람도 같이 껐어요. 05:25에 한 번만 더 물어볼게요.'), findsOneWidget);
    });

    // An Android phone does that when its display is turned off meanwhile.
    wakeTest('says nothing of a low sound once it is loud again', (
      tester,
    ) async {
      final morning = call(mission: WakeMission.duty);
      await ring(tester, morning);
      await show(tester);
      await tap(tester, '근무 고르기');
      expect(find.text('데이 기상 · 소리는 줄였어요'), findsOneWidget);
      await ring(tester, morning);
      expect(find.text('데이 기상 · 소리는 줄였어요'), findsNothing);
      expect(find.text('데이 기상 · 12월 12일 (토)'), findsOneWidget);
      expect(findText('오늘은 어떤 날이에요?'), findsOneWidget);
      // Whoever goes on has it turned down again.
      phone.calls.clear();
      await tap(tester, '나이트');
      expect(phone.names, contains('hush'));
      expect(find.text('데이 기상 · 소리는 줄였어요'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
    });

    wakeTest('a wrong one rests, then the four lie anew', (tester) async {
      await ring(tester, call(mission: WakeMission.duty));
      await show(tester);
      await tap(tester, '근무 고르기');
      await tap(tester, '나이트');
      expect(findText('달력에는 다른 근무로 적혀 있어요'), findsOneWidget);
      // In the meantime nothing can be hit by chance.
      await tap(tester, '데이');
      expect(findText('됐어요'), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      await tap(tester, '데이');
      expect(findText('됐어요'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1200));
    });

    wakeTest('can be told by ear', (tester) async {
      final handle = tester.ensureSemantics();
      await ring(tester, call(mission: WakeMission.duty));
      await show(tester);
      await tap(tester, '근무 고르기');
      final tile = tester.getSemantics(find.text('데이'));
      expect(tile.label, '데이');
      expect(tile.flagsCollection.isButton, isTrue);
      expect(tile.flagsCollection.isEnabled, Tristate.isTrue);
      handle.dispose();
    });
  });

  group('the light', () {
    Future<void> begin(WidgetTester tester, double lux) async {
      await ring(tester, call(mission: WakeMission.light));
      await show(tester);
      await tap(tester, '불 켜러 가기');
      await phone.sense('light', lux);
      await tester.pump(const Duration(milliseconds: 1300));
    }

    wakeTest('has to stay on for a moment', (tester) async {
      await begin(tester, 1);
      expect(find.text('아직 어두워요'), findsOneWidget);
      await phone.sense('light', 300);
      await tester.pump(const Duration(milliseconds: 300));
      // A car went by.
      await phone.sense('light', 2);
      await tester.pump(const Duration(seconds: 2));
      expect(session.isWon, isFalse);
      await phone.sense('light', 300);
      await tester.pump(const Duration(seconds: 1));
      expect(session.isWon, isTrue);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(session.step, WakeStep.done);
      // Nothing looks through the camera any longer.
      expect(
        phone.calls.last.$1 == 'sense' || phone.names.last == 'sense',
        isTrue,
      );
      expect((phone.calls.last.$2! as Map)['kind'], isNull);
    });

    wakeTest('says how far it is', (tester) async {
      await begin(tester, 0);
      await phone.sense('light', 6);
      await tester.pump();
      expect(find.text('밝아지고 있어요'), findsOneWidget);
      expect(session.isWon, isFalse);
    });

    wakeTest('is no task in a bright room', (tester) async {
      await begin(tester, 180);
      expect(findText('오늘은 어떤 날이에요?'), findsOneWidget);
      expect(findText('방이 벌써 밝아서 근무로 물어봐요'), findsOneWidget);
    });
  });

  group('a mission the phone cannot do', () {
    wakeTest('becomes the duty of the day', (tester) async {
      phone.canSense = false;
      await ring(tester, call(mission: WakeMission.walk));
      await show(tester);
      await tap(tester, '걷기 시작');
      expect(findText('오늘은 어떤 날이에요?'), findsOneWidget);
      expect(findText('걸음을 셀 수 없어서 근무로 물어봐요'), findsOneWidget);
    });

    wakeTest('or a sum, where the duties are not known', (tester) async {
      phone.canSense = false;
      await ring(tester, call(mission: WakeMission.light, hasDuties: false));
      await show(tester);
      await tap(tester, '불 켜러 가기');
      expect(findTextContaining('시간 동안 줘요'), findsOneWidget);
    });
  });

  group('thirty steps', () {
    wakeTest('turn it off', (tester) async {
      await ring(tester, call(mission: WakeMission.walk));
      await show(tester);
      await tap(tester, '걷기 시작');
      expect(find.bySemanticsLabel('30걸음 가운데 0걸음'), findsOneWidget);
      final start = now;
      // Two steps a second, told 25 times a second.
      for (var tick = 0; tick < 25 * 18; tick++) {
        now = start.add(Duration(milliseconds: 40 * tick));
        final beat = (tick * 40 % 500) / 500;
        await phone.sense('motion', 1 + (beat < .2 ? .35 : -.09));
        if (tick % 25 == 0) await tester.pump();
        if (session.isWon) break;
      }
      expect(session.isWon, isTrue);
      await tester.pump();
      expect(find.text('30'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(session.step, WakeStep.done);
    });
  });

  group('a thing before the camera', () {
    wakeTest('is the one or it is not', (tester) async {
      await ring(tester, call(mission: WakeMission.scan));
      await show(tester);
      await tap(tester, '사원증 찍기');
      expect(findText('사원증을 맞춰 주세요'), findsOneWidget);
      await phone.sense('code', false);
      await tester.pump();
      expect(findText('등록해 둔 것과 달라요'), findsOneWidget);
      await phone.sense('code', true);
      await tester.pump();
      expect(session.isWon, isTrue);
      await tester.pump(const Duration(milliseconds: 1200));
    });

    wakeTest('makes way for the duty of the day where it is not read', (
      tester,
    ) async {
      await ring(tester, call(mission: WakeMission.scan));
      await show(tester);
      await tap(tester, '사원증 찍기');
      await tester.pump(const Duration(seconds: 14));
      expect(findText('안 읽히면 근무 고르기로 끄기'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tap(tester, '안 읽히면 근무 고르기로 끄기');
      expect(session.mission, WakeMission.duty);
      expect(session.step, WakeStep.mission);
      expect(findText('오늘 근무를 맞히면 꺼져요'), findsOneWidget);
    });
  });

  wakeTest('the drops of a drip are worked out', (tester) async {
    await ring(tester, call(mission: WakeMission.drip));
    await show(tester);
    await tap(tester, '문제 보기');
    // December 12: a thousand in eight hours.
    expect(findText('1,000mL를 8시간 동안 줘요'), findsOneWidget);
    await tap(tester, '56');
    expect(findText('조금 달라요. 천천히 다시 해 봐요'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tap(tester, '42');
    expect(session.isWon, isTrue);
    await tester.pump(const Duration(milliseconds: 1200));
  });

  wakeTest('the question later takes a tap', (tester) async {
    final asked = WakeCall.question(
      call(mission: WakeMission.duty),
      at.add(const Duration(minutes: 3)),
    );
    await ring(tester, asked);
    await show(tester);
    expect(findText('일어나 있나요?'), findsOneWidget);
    expect(find.text('06:20 출발 · 07:00 시작'), findsOneWidget);
    expect(find.text('그냥 끄기'), findsNothing);
    await tap(tester, '일어났어요');
    expect(findText('이제 그만 물어볼게요'), findsOneWidget);
    expect(phone.extras, isEmpty);
  });

  group('a trial', () {
    wakeTest('that was heard', (tester) async {
      await ring(tester, WakeCall.trial(at));
      await show(tester);
      await tap(tester, '잘 들려요');
      expect(findText('잘 울렸어요'), findsOneWidget);
      expect(phone.watch.records.value.single.offAt, isNotNull);
      await tap(tester, '점검으로 돌아가기');
      expect(gone, ['close']);
    });

    wakeTest('that was not', (tester) async {
      await ring(tester, WakeCall.trial(at));
      await show(tester);
      await tap(tester, '안 들려요');
      expect(findText('소리를 키워 주세요'), findsOneWidget);
      expect(findTextContaining('폰 옆 버튼으로'), findsOneWidget);
      // Nobody is to read later that it was.
      expect(phone.watch.records.value, isEmpty);
    });

    wakeTest('that was not, on an iPhone', platform: TargetPlatform.iOS, (
      tester,
    ) async {
      await ring(tester, WakeCall.trial(at));
      await show(tester);
      await tap(tester, '안 들려요');
      expect(findTextContaining('‘사운드 및 햅틱’'), findsOneWidget);
    });
  });

  testWidgets('a rehearsal tells the phone nothing', (tester) async {
    phone = FakeWakePhone();
    gone = [];
    now = at;
    session = WakeSession.rehearse(
      call(mission: WakeMission.duty, asksAgain: true),
      now: () => now,
    );
    await show(tester, canOpenRoster: false);
    await tap(tester, '근무 고르기');
    expect(find.text('데이 기상'), findsOneWidget);
    await tap(tester, '데이');
    await tester.pump(const Duration(milliseconds: 1200));
    expect(findTextContaining('진짜 알람은 5분 뒤에'), findsOneWidget);
    await tap(tester, '설정으로 돌아가기');
    expect(gone, ['close']);
    expect(phone.names, isEmpty);
    session.dispose();
  });

  for (final (name, size, scale) in const [
    ('a small phone', Size(320, 568), 1.0),
    ('a small phone with large letters', Size(320, 568), 2.0),
    ('a phone with the largest letters', Size(390, 844), 3.1),
    ('a phone on its side', Size(740, 360), 1.0),
    ('a tablet', Size(820, 1180), 1.0),
  ]) {
    for (final mission in [null, ...WakeMission.values]) {
      wakeTest('$name has room for ${mission?.code ?? 'a tap'}', (
        tester,
      ) async {
        await ring(tester, call(mission: mission, asksAgain: true));
        await show(tester, size: size, textScale: scale);
        expect(tester.takeException(), isNull);
        if (mission != null) {
          await tester.ensureVisible(find.byType(WakeButton));
          await tester.tap(find.byType(WakeButton));
          await settle(tester);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('그냥 끄기'));
          await tester.tap(find.text('그냥 끄기'));
          await tester.pump();
          expect(session.step, WakeStep.quitting);
        }
        session.turnOff();
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(button('근무표 보기'));
        await tester.tap(button('근무표 보기'));
        expect(gone, ['roster']);
      });
    }
  }
}
