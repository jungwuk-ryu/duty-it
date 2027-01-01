import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter/foundation.dart';

/// What a ringing alarm is there for.
enum WakePageKind {
  wake('WAKE'),
  nap('NAP'),
  afterNight('AFTER_NIGHT'),

  /// Asks once more, some minutes after a mission.
  question('ASK'),

  /// To hear whether it rings at all.
  trial('TEST');

  const WakePageKind(this.code);

  final String code;

  static WakePageKind fromCode(Object? code) =>
      values.where((kind) => kind.code == code).firstOrNull ?? wake;

  static WakePageKind _of(WakeKind kind) => switch (kind) {
    WakeKind.wake => wake,
    WakeKind.nap => nap,
    WakeKind.afterNight => afterNight,
  };
}

/// What the page of a ringing alarm shows. It goes along with the alarm: over
/// a locked phone this page is all there is of the app, and nothing of the
/// roster can be read.
@immutable
class WakePage {
  const WakePage({
    required this.kind,
    this.day,
    this.leavesAt,
    this.startsAt,
    this.endsAt,
    this.why,
    this.mission,
    this.thing = WakeThing.badge,
    this.code,
    this.duties = const [],
    this.asksAgain = false,
    this.isTogether = false,
  });

  /// What another version of the app left there is no reason for a page that
  /// cannot be opened: then it takes a tap.
  factory WakePage.parse(Object? text) {
    try {
      return WakePage.fromJson(
        jsonDecode(text! as String) as Map<String, dynamic>,
      );
    } catch (_) {
      return const WakePage(kind: WakePageKind.wake);
    }
  }

  factory WakePage.fromJson(Map<String, dynamic> json) {
    DateTime? time(String name) => DateTime.tryParse('${json[name]}');
    return WakePage(
      kind: WakePageKind.fromCode(json['kind']),
      day: time('day'),
      leavesAt: time('leavesAt'),
      startsAt: time('startsAt'),
      endsAt: time('endsAt'),
      why: json['why'] as String?,
      mission: json['mission'] == null
          ? null
          : WakeMission.fromCode(json['mission']),
      thing: WakeThing.fromCode(json['thing']),
      code: json['code'] as String?,
      duties: [
        for (final duty in json['duties'] as List? ?? const [])
          if (duty case {'id': final String id})
            DutyType.fromValue(id, duty.cast<String, dynamic>()),
      ],
      asksAgain: json['asksAgain'] == true,
      isTogether: json['isTogether'] == true,
    );
  }

  final WakePageKind kind;

  /// The day the duty starts on. The times are of Korea's wall clock, kept in
  /// UTC fields.
  final DateTime? day;
  final DateTime? leavesAt;
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Why this morning takes more than a tap.
  final String? why;
  final WakeMission? mission;
  final WakeThing thing;

  /// What [thing] is told by, in a form only this phone can check.
  final String? code;

  /// The duty of the day, and others to pick it out of. Any mission may end
  /// up there: a camera can be covered, and a room be light already.
  final List<DutyType> duties;
  final bool asksAgain;

  /// Whether those who get up for the same duty are to be seen once it is off.
  final bool isTogether;

  /// `06:20 출발 · 07:00 시작`, as far as it is known.
  String get times => [
    if (leavesAt case final leaves?) '${DutyWords.clockOf(leaves)} 출발',
    if (startsAt case final starts?) '${DutyWords.clockOf(starts)} 시작',
  ].join(' · ');

  Map<String, Object?> toJson() => {
    'kind': kind.code,
    'day': ?day?.toIso8601String(),
    'leavesAt': ?leavesAt?.toIso8601String(),
    'startsAt': ?startsAt?.toIso8601String(),
    'endsAt': ?endsAt?.toIso8601String(),
    'why': ?why,
    if (mission case final mission?) ...{
      'mission': mission.code,
      if (mission == WakeMission.scan) ...{'thing': thing.code, 'code': ?code},
      'duties': [
        for (final duty in duties) {'id': duty.id, ...duty.toValue()},
      ],
    },
    if (asksAgain) 'asksAgain': true,
    if (isTogether) 'isTogether': true,
  };
}

/// An alarm as it is given to the phone: all it takes to ring and to say what
/// for, with the app closed.
@immutable
class WakeCall {
  const WakeCall({
    required this.key,
    required this.rings,
    required this.title,
    required this.text,
    required this.page,
    this.task,
    this.softFor = Duration.zero,
    this.checksAt,
  });

  /// What the phone kept of it, or null where that makes no alarm.
  static WakeCall? fromJson(Map<String, dynamic> json) {
    final rings = [
      for (final time in json['rings'] as List? ?? const [])
        if (time is int) DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
    ];
    final key = json['key'];
    if (key is! String || rings.isEmpty) return null;
    return WakeCall(
      key: key,
      rings: rings,
      title: '${json['title'] ?? ''}',
      text: '${json['text'] ?? ''}',
      page: WakePage.parse(json['page']),
      task: json['task'] as String?,
    );
  }

  /// The alarm of a roster. [code] is what the thing for a mission is told by,
  /// and [isReported] whether an account hears that they got up.
  factory WakeCall.of(
    WakeAlarm alarm, {
    required DutyRoster roster,
    required WakeSettings settings,
    String? code,
    bool isReported = false,
  }) {
    final shift = alarm.shift;
    final rings = alarm.ringsAt.seoulInstant;
    final mission = alarm.mission;
    final isAfterNight = alarm.kind == WakeKind.afterNight;
    final page = WakePage(
      kind: WakePageKind._of(alarm.kind),
      day: alarm.day,
      leavesAt: isAfterNight ? null : alarm.leavesAt,
      startsAt: isAfterNight ? null : shift.start,
      endsAt: shift.end,
      why: alarm.hard?.sentence ?? (mission == null ? null : '미션을 끝내야 꺼져요'),
      mission: mission,
      thing: settings.thing,
      code: code,
      duties: mission == null ? const [] : _choicesFor(shift.type),
      asksAgain: mission != null && settings.asksAgain,
      isTogether:
          isReported && settings.wakesTogether && alarm.kind == WakeKind.wake,
    );
    return WakeCall(
      key: alarm.key,
      rings: [
        rings,
        for (final minutes in alarm.backups)
          rings.add(Duration(minutes: minutes)),
      ],
      title: alarm.label,
      text: isAfterNight ? _nextAfter(alarm, roster) : page.times,
      task: mission == null ? null : taskFor(mission, settings.thing),
      softFor: settings.vibratesFirst
          ? const Duration(minutes: 3)
          : Duration.zero,
      checksAt: settings.checksEvening ? alarm.checksAt.seoulInstant : null,
      page: page,
    );
  }

  /// Asks once more whether they are up, five minutes after a mission.
  factory WakeCall.question(WakeCall answered, DateTime now) => WakeCall(
    key: '${answered.key}:${WakePageKind.question.code}',
    rings: [now.toUtc().add(const Duration(minutes: 5))],
    title: '일어나 있나요?',
    text: '한 번만 꺼 주세요',
    softFor: const Duration(minutes: 1),
    page: WakePage(
      kind: WakePageKind.question,
      day: answered.page.day,
      leavesAt: answered.page.leavesAt,
      startsAt: answered.page.startsAt,
      endsAt: answered.page.endsAt,
      isTogether: answered.page.isTogether,
    ),
  );

  /// Rings in a moment, to hear and see that it does.
  factory WakeCall.trial(DateTime now) => WakeCall(
    key: WakePageKind.trial.code,
    rings: [now.toUtc().add(const Duration(seconds: 10))],
    title: '시험 알람',
    text: '잘 들리면 꺼 주세요',
    page: const WakePage(kind: WakePageKind.trial),
  );

  /// The same for one alarm wherever its time moves to.
  final String key;

  /// When it rings, as instants: the alarm itself, then its backups.
  final List<DateTime> rings;
  final String title;
  final String text;

  /// What to do before it is quiet, as the button says that leads there. Null
  /// where a tap will do.
  final String? task;

  /// How long the first ring only buzzes.
  final Duration softFor;

  /// When an Android phone looks once more whether it is going to be heard, as
  /// an instant. It says something only where it may not.
  final DateTime? checksAt;
  final WakePage page;

  /// Some time after the last ring nobody waits for an answer any more.
  DateTime get endsAt => rings.last.add(const Duration(minutes: 10));

  /// The way out of bed, as a button says it.
  static String taskFor(WakeMission mission, WakeThing thing) =>
      switch (mission) {
        WakeMission.scan => switch (thing) {
          WakeThing.badge => '사원증 찍기',
          WakeThing.bath => '욕실로 가서 찍기',
          WakeThing.door => '현관으로 가서 찍기',
        },
        WakeMission.light => '불 켜러 가기',
        WakeMission.walk => '걷기 시작',
        WakeMission.drip => '문제 보기',
        WakeMission.duty || WakeMission.mix => '근무 고르기',
      };

  /// Who gets up after a night wants to know what is next.
  static String _nextAfter(WakeAlarm alarm, DutyRoster roster) {
    final next = roster.shiftAfter(alarm.ringsAt);
    if (next == null) return '${DutyWords.clockOf(alarm.shift.end)} 퇴근';
    final day = switch (AppUtils.calendarDay(next.start)
        .difference(AppUtils.calendarDay(alarm.ringsAt))
        .inDays) {
      0 => '오늘',
      1 => '내일',
      _ => DutyWords.date(next.start),
    };
    return '다음 근무 $day ${DutyWords.clockOf(next.start)} ${next.type.name}';
  }

  /// The one of the day first, then those it is easily taken for.
  static List<DutyType> _choicesFor(DutyType type) => {
    type.id: type,
    for (final id in const ['D', 'E', 'N', 'O', 'V'])
      if (id != type.id) id: DutyType.builtInById[id]!,
  }.values.take(4).toList();

  Map<String, Object?> toJson() => {
    'key': key,
    'rings': [for (final ring in rings) ring.millisecondsSinceEpoch],
    'title': title,
    'text': text,
    'task': ?task,
    if (softFor > Duration.zero) 'softMillis': softFor.inMilliseconds,
    'checksAt': ?checksAt?.millisecondsSinceEpoch,
    'page': jsonEncode(page),
  };

  /// The day and kind of duty as the account knows the alarm by, or null for
  /// one that is of no roster.
  static ({String day, String kind})? dutyOf(String key) =>
      switch (key.split(':')) {
        [final day, final kind] => (day: day, kind: kind),
        _ => null,
      };
}

enum WakePhase {
  sounding('SOUNDING'),

  /// Hardly to be heard, while someone does what turns it off.
  hushed('HUSHED'),

  /// Quiet until it rings again.
  waiting('WAITING'),

  /// The same, because they asked for some minutes more.
  snoozed('SNOOZED');

  const WakePhase(this.code);

  final String code;
}

/// An alarm that rings, from its first ring until it is answered.
@immutable
class WakeRinging {
  const WakeRinging({
    required this.call,
    required this.index,
    required this.phase,
  });

  final WakeCall call;

  /// Which of [WakeCall.rings] it is at.
  final int index;
  final WakePhase phase;

  DateTime get at => call.rings[index];

  /// When it rings again if nobody answers, or null after the last one.
  DateTime? get next => call.rings.elementAtOrNull(index + 1);
}

/// What became of an alarm that rang.
@immutable
class WakeRecord {
  const WakeRecord({
    required this.key,
    required this.title,
    required this.at,
    this.rangAt,
    this.offAt,
    this.isSent = false,
  });

  static WakeRecord? fromJson(Map<String, dynamic> json) {
    DateTime? time(String name) => json[name] is int
        ? DateTime.fromMillisecondsSinceEpoch(json[name] as int, isUtc: true)
        : null;
    final (key, at) = (json['key'], time('at'));
    if (key is! String || at == null) return null;
    return WakeRecord(
      key: key,
      title: '${json['title'] ?? ''}',
      at: at,
      rangAt: time('rangAt'),
      offAt: time('offAt'),
      isSent: json['isSent'] == true,
    );
  }

  final String key;
  final String title;

  /// When it was to ring.
  final DateTime at;
  final DateTime? rangAt;
  final DateTime? offAt;

  /// Whether the account knows that they are up.
  final bool isSent;
}
