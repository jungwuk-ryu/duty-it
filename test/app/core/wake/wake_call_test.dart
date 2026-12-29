import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  /// The alarms of [ids] from December 8, 2026 on, forty minutes from work.
  Map<String, WakeCall> calls(
    String ids, {
    WakeSettings settings = const WakeSettings(),
    List<DutyType> types = const [],
    List<WakeMission> missions = const [WakeMission.duty],
    int? commute = 40,
    bool isReported = false,
  }) {
    final roster = dutyRoster('2026-12-08', ids, types: types);
    final plan = WakePlan.of(
      roster,
      timing: DutyTiming(commuteMinutes: commute),
      settings: settings,
      from: dutyDate('2026-12-01'),
      to: dutyDate('2027-12-01'),
      missions: missions,
    );
    return {
      for (final alarm in plan.alarms)
        alarm.key: WakeCall.of(
          alarm,
          roster: roster,
          settings: settings,
          code: 'salt.mark',
          isReported: isReported,
        ),
    };
  }

  /// What the phone hands back of it.
  WakeCall echo(WakeCall call) =>
      WakeCall.fromJson(jsonDecode(jsonEncode(call)) as Map<String, dynamic>)!;

  test('is handed over in the words both phones read', () {
    final call = calls('D N N O D')['2026-12-12:WAKE']!;
    final json = jsonDecode(jsonEncode(call)) as Map<String, dynamic>;
    expect(json.keys, [
      'key',
      'rings',
      'title',
      'text',
      'task',
      'checksAt',
      'page',
    ]);
    expect(json['rings'], [
      DateTime.utc(2026, 12, 11, 20, 20).millisecondsSinceEpoch,
      DateTime.utc(2026, 12, 11, 20, 25).millisecondsSinceEpoch,
      DateTime.utc(2026, 12, 11, 20, 32).millisecondsSinceEpoch,
    ]);
    expect(
      json['checksAt'],
      DateTime.utc(2026, 12, 11, 12).millisecondsSinceEpoch,
    );
    // Kept as it is, and read by nobody but the page.
    expect(json['page'], isA<String>());
  });

  test('has the phone look itself over only for who wants that', () {
    const settings = WakeSettings(checksEvening: false);
    final call = calls('D', settings: settings).values.single;
    expect(call.checksAt, isNull);
    expect(call.toJson().keys, isNot(contains('checksAt')));
  });

  test('comes back with all its page shows', () {
    final given = calls(
      'D N N O D',
      settings: const WakeSettings(
        mission: WakeMission.scan,
        thing: WakeThing.bath,
      ),
      missions: const [WakeMission.duty, WakeMission.scan],
    )['2026-12-12:WAKE']!;
    final call = echo(given);
    expect(call.rings, given.rings);
    expect(call.task, '욕실로 가서 찍기');
    final page = call.page;
    expect(page.kind, WakePageKind.wake);
    expect(page.day, dutyDate('2026-12-12'));
    expect(page.leavesAt, dutyTime('2026-12-12 06:20'));
    expect(page.startsAt, dutyTime('2026-12-12 07:00'));
    expect(page.endsAt, dutyTime('2026-12-12 15:00'));
    expect(page.mission, WakeMission.scan);
    expect(page.thing, WakeThing.bath);
    expect(page.code, 'salt.mark');
    expect(page.asksAgain, isTrue);
  });

  test('brings the duty of the day and three it could be taken for', () {
    final own = DutyType.fromValue('early', const {
      'letter': 'M',
      'name': '중간',
      'kind': 'DAY',
      'startMinute': 540,
      'endMinute': 1080,
    });
    final page = echo(calls('D N N O early', types: [own])['2026-12-12:WAKE']!)
        .page;
    expect([for (final it in page.duties) it.name], ['중간', '데이', '이브닝', '나이트']);
    expect(page.duties.first, own);
  });

  test('says when it leaves only once that is known', () {
    final all = calls(
      'E',
      commute: null,
      settings: const WakeSettings(eveningOn: true),
    );
    expect(all.values.single.text, '15:00 시작');
  });

  test('says after a night what comes next', () {
    String text(String ids, String key) => calls(ids)[key]!.text;
    expect(text('N', '2026-12-08:AFTER_NIGHT'), '07:00 퇴근');
    expect(text('N O O D', '2026-12-08:AFTER_NIGHT'), '다음 근무 12월 11일 07:00 데이');
    expect(text('N - E', '2026-12-08:AFTER_NIGHT'), '다음 근무 내일 15:00 이브닝');
    // What is over by now is not next.
    expect(calls('N')['2026-12-08:AFTER_NIGHT']!.page.leavesAt, isNull);
  });

  test('buzzes first for who does not sleep alone', () {
    final call = calls(
      'D',
      settings: const WakeSettings(vibratesFirst: true),
    ).values.single;
    expect(call.toJson()['softMillis'], 180000);
  });

  test('asks once more five minutes after a mission', () {
    final call = calls('D N N O D')['2026-12-12:WAKE']!;
    final question = echo(
      WakeCall.question(call, DateTime.utc(2026, 12, 11, 20, 23)),
    );
    expect(question.key, '2026-12-12:WAKE:ASK');
    expect(question.rings, [DateTime.utc(2026, 12, 11, 20, 28)]);
    expect(question.page.kind, WakePageKind.question);
    expect(question.page.leavesAt, call.page.leavesAt);
    expect(question.page.asksAgain, isFalse);
    // The account hears of the alarm itself, and of nothing else.
    expect(WakeCall.dutyOf(call.key), (day: '2026-12-12', kind: 'WAKE'));
    expect(WakeCall.dutyOf(question.key), isNull);
    expect(WakeCall.dutyOf(WakeCall.trial(DateTime.now()).key), isNull);
  });

  test('shows others only on a morning they are asked after', () {
    bool isTogether(String key, {bool wants = true, bool isReported = true}) =>
        echo(
          calls(
            'D N N O D',
            settings: WakeSettings(wakesTogether: wants),
            isReported: isReported,
          )[key]!,
        ).page.isTogether;
    const morning = '2026-12-12:WAKE';
    expect(isTogether(morning), isTrue);
    expect(isTogether(morning, wants: false), isFalse);
    // Without an account there is nobody to ask.
    expect(isTogether(morning, isReported: false), isFalse);
    // Whoever slept before or after a night did so alone.
    expect(isTogether('2026-12-09:NAP'), isFalse);
    expect(isTogether('2026-12-10:AFTER_NIGHT'), isFalse);

    final call = calls('D N N O D', isReported: true)[morning]!;
    expect(
      echo(WakeCall.question(call, call.rings.first)).page.isTogether,
      isTrue,
    );
  });

  test('can be turned off whatever its page says', () {
    for (final page in [null, '', 'x', '[]', '{"kind": 3, "duties": "D"}']) {
      final call = WakeCall.fromJson({
        'key': '2026-12-12:WAKE',
        'rings': [1000],
        'title': '데이 기상',
        'text': '',
        'page': page,
      })!;
      expect(call.page.mission, isNull, reason: page);
      expect(call.page.kind, WakePageKind.wake, reason: page);
    }
    expect(WakeCall.fromJson({'key': 'a', 'rings': <int>[]}), isNull);
  });
}
