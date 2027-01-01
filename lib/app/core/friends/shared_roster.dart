import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

const _minutesPerDay = 24 * 60;

/// A day of somebody's roster as their friends see it.
@immutable
class SharedDay {
  const SharedDay(this.type, {this.freeFrom});

  /// Reads what the server says of a friend's day. It names no days off, so
  /// that nobody learns of a sick leave.
  factory SharedDay.fromValue(Map<String, dynamic> value) {
    T? field<T>(String name) => value[name] is T ? value[name] as T : null;
    final kind = DutyKind.fromCode(value['kind']);
    final (letter, name) = switch (kind) {
      DutyKind.off => ('O', '쉬는 날'),
      DutyKind.leave => ('휴', '휴가'),
      _ => (
        field<String>('letter') ?? '?',
        field<String>('name') ?? kind.label,
      ),
    };
    final start = field<int>('startMinute');
    final end = field<int>('endMinute');
    return SharedDay(
      DutyType(
        id: '${kind.code}/$letter/$name/$start/$end',
        letter: letter,
        name: name,
        kind: kind,
        startMinute: start,
        endMinute: end,
        // Which half of the day it takes is not said.
        leaveQuarters: field<bool>('partial') ?? false ? 2 : 0,
      ),
      freeFrom: field<int>('freeFromMinute'),
    );
  }

  final DutyType type;

  /// On a day off after a night, the minute its sleep ends. Null where the day
  /// is free from the morning on.
  final int? freeFrom;

  /// A leave that takes only part of the day.
  bool get isPartial =>
      type.isOff && type.leaveQuarters > 0 && type.leaveQuarters < 4;

  Map<String, dynamic> toValue() => {
    'kind': type.kind.code,
    if (!type.isOff) 'letter': type.letter,
    if (!type.isOff) 'name': type.name,
    'startMinute': ?type.startMinute,
    'endMinute': ?type.endMinute,
    'partial': isPartial,
    'freeFromMinute': ?freeFrom,
  };

  @override
  bool operator ==(Object other) =>
      other is SharedDay && other.type == type && other.freeFrom == freeFrom;

  @override
  int get hashCode => Object.hash(type, freeFrom);
}

/// From one minute to another of a day, past [_minutesPerDay] on the next.
typedef SleepTime = ({int start, int end});

/// A roster as friends see it: only the days somebody shows them, and of days
/// off no more than that they are.
///
/// What is worked out from it uses the same margins for everybody, not the
/// person's own way to work, so that two friends see the same time on both
/// their phones.
@immutable
class SharedRoster {
  const SharedRoster({this.days = const {}, this.sleeps = const {}});

  /// Reads what the server says of one friend, where days alike come together.
  factory SharedRoster.fromValue(Map<String, dynamic> value) {
    Iterable<(DateTime, Map<String, dynamic>)> each(String name) sync* {
      for (final item in (value[name] as List).cast<Map<String, dynamic>>()) {
        for (final date in (item['dates'] as List).cast<String>()) {
          yield (DateTime.parse('${date}T00:00:00Z'), item);
        }
      }
    }

    return SharedRoster(
      days: {for (final (day, item) in each('duties')) day: .fromValue(item)},
      sleeps: {
        for (final (day, item) in each('sleeps'))
          day: (
            start: item['startMinute'] as int,
            end: item['endMinute'] as int,
          ),
      },
    );
  }

  /// One's own roster from [from] to [to], as a friend who is shown all of it
  /// would see it.
  factory SharedRoster.of(
    DutyRoster roster, {
    required DateTime from,
    required DateTime to,
  }) {
    final days = <DateTime, SharedDay>{};
    final sleeps = <DateTime, SleepTime>{};
    for (var day = from; !day.isAfter(to); day = DutyRoster.dayAfter(day)) {
      final sleep = _sleepOn(day, roster.typeOn);
      if (sleep != null) sleeps[day] = sleep;
      final type = roster.typeOn(day);
      if (type == null) continue;
      days[day] = SharedDay(type, freeFrom: type.isOff ? sleep?.end : null);
    }
    return SharedRoster(days: days, sleeps: sleeps);
  }

  static const empty = SharedRoster();

  /// How long a night is slept off, as the server counts it.
  static const _sleepMinutes = 7 * 60;

  /// The hours somebody would meet others in: from the morning to late in the
  /// evening, or not as late when the next day starts early.
  static const _morning = 9 * 60;
  static const _lateEvening = 23 * 60;
  static const _earlyEvening = 21 * 60;
  static const _earlyStart = 10 * 60;

  /// Getting home from work, and getting ready and going there.
  static const _wayHome = 40;
  static const _wayToWork = 80;

  /// Before the first night there is a nap to take, with the time to fall
  /// asleep and to wake up again.
  static const _beforeNight = 390;
  static const _nightMorning = 11 * 60;

  final Map<DateTime, SharedDay> days;

  /// When a night is slept off, by the day of the sleep. A friend's is there
  /// only if they show it.
  final Map<DateTime, SleepTime> sleeps;

  bool get isEmpty => days.isEmpty;

  SharedDay? on(DateTime day) => days[day];
  DutyType? typeOn(DateTime day) => days[day]?.type;

  /// The sleep after the night that ended on [day].
  static SleepTime? _sleepOn(
    DateTime day,
    DutyType? Function(DateTime) typeOn,
  ) {
    // A night that is over before its midnight is slept off the same day.
    for (final (type, before) in [
      (typeOn(DutyRoster.dayAfter(day, -1)), _minutesPerDay),
      (typeOn(day), 0),
    ]) {
      if (type == null || !type.isNight || !type.hasTimes) continue;
      final end = type.startMinute! + type.length - before;
      if (end >= 0 && end < _minutesPerDay) {
        return (start: end, end: end + _sleepMinutes);
      }
    }
    return null;
  }

  /// The time there is for others on [day].
  Freedom freedomOn(DateTime day) {
    final today = days[day];
    if (today == null) return Freedom.unknown;
    final type = today.type;
    final next = typeOn(DutyRoster.dayAfter(day));
    final isEarlyNext =
        next != null &&
        next.isShift &&
        next.hasTimes &&
        next.startMinute! < _earlyStart;
    final evening = isEarlyNext ? _earlyEvening : _lateEvening;

    switch (type.kind) {
      case DutyKind.off || DutyKind.leave:
        // Which half of the day is off is not known.
        if (today.isPartial) return Freedom.unknown;
        final from = today.freeFrom;
        if (from == null) {
          return Freedom(FreeTime(_morning, evening, isWholeDay: true));
        }
        return from < evening ? Freedom(FreeTime(from, evening)) : Freedom.none;
      case DutyKind.call:
        return Freedom.none;
      case DutyKind.unknown:
        return Freedom.unknown;
      case DutyKind.day ||
          DutyKind.evening ||
          DutyKind.night ||
          DutyKind.education:
        if (!type.hasTimes) return Freedom.unknown;
    }

    final sleep = _sleepOn(day, typeOn);
    final isAfterNight = typeOn(DutyRoster.dayAfter(day, -1))?.isNight ?? false;
    final start = type.startMinute!;
    if (type.isNight) {
      // Between two nights there is sleep and little else.
      if (isAfterNight || start - _beforeNight <= _nightMorning) {
        return Freedom.none;
      }
      return Freedom(FreeTime(_nightMorning, start - _beforeNight));
    }
    final before = FreeTime(
      isAfterNight ? sleep?.end ?? _morning + _sleepMinutes : _morning,
      start - _wayToWork,
    );
    final after = FreeTime(start + type.length + _wayHome, evening);
    final longer = after.length >= before.length ? after : before;
    return longer.length > 0 ? Freedom(longer) : Freedom.none;
  }

  /// Whether nothing takes any of [day], not even sleep after a night.
  bool isFreeOn(DateTime day) => freedomOn(day).time?.isWholeDay ?? false;

  /// All the days that [isFreeOn] is true for.
  Set<DateTime> get freeDays => days.keys.where(isFreeOn).toSet();

  /// Those of [days], one after the other, that I have off as well by my
  /// [roster].
  Set<DateTime> offWith(DutyRoster roster, List<DateTime> days) {
    if (days.isEmpty) return const {};
    final mine = SharedRoster.of(
      roster,
      // The night before the first is slept off on it.
      from: DutyRoster.dayAfter(days.first, -1),
      to: days.last,
    );
    return {
      for (final day in days)
        if (mine.isFreeOn(day) && isFreeOn(day)) day,
    };
  }

  /// The same as others are shown it, who learn of no leave what it is for.
  SharedRoster get asSeen => SharedRoster(
    days: {
      for (final MapEntry(key: day, value: shown) in days.entries)
        day: shown.type.isOff ? .fromValue(shown.toValue()) : shown,
    },
    sleeps: sleeps,
  );

  /// The days that both read from now on, or all of [other]'s where they
  /// differ: it is the later answer.
  SharedRoster updatedWith(
    SharedRoster other, {
    required DateTime from,
    required DateTime to,
  }) {
    bool isOutside(DateTime day) => day.isBefore(from) || day.isAfter(to);
    return SharedRoster(
      days: {
        for (final MapEntry(key: day, value: shown) in days.entries)
          if (isOutside(day)) day: shown,
        ...other.days,
      },
      sleeps: {
        for (final MapEntry(key: day, value: sleep) in sleeps.entries)
          if (isOutside(day)) day: sleep,
        ...other.sleeps,
      },
    );
  }

  /// Writes it the way the server does, days alike together.
  Map<String, dynamic> toValue() {
    final alike = <SharedDay, List<DateTime>>{};
    for (final MapEntry(key: day, value: shown) in days.entries) {
      (alike[shown] ??= []).add(day);
    }
    final asleep = <SleepTime, List<DateTime>>{};
    for (final MapEntry(key: day, value: sleep) in sleeps.entries) {
      (asleep[sleep] ??= []).add(day);
    }
    List<String> dates(List<DateTime> days) => [
      for (final day in days) AppUtils.formatIsoDate(day),
    ];
    return {
      'duties': [
        for (final MapEntry(key: shown, value: days) in alike.entries)
          {...shown.toValue(), 'dates': dates(days)},
      ],
      'sleeps': [
        for (final MapEntry(key: sleep, value: days) in asleep.entries)
          {
            'startMinute': sleep.start,
            'endMinute': sleep.end,
            'dates': dates(days),
          },
      ],
    };
  }
}

/// What somebody is doing, as far as it matters for writing to them.
enum PersonState {
  free,
  beforeWork,
  working,

  /// Home from a night, in the hours most people sleep it off.
  sleeping,
  unknown,
}

/// How a friend's day stands at a moment, in the words to show for it.
@immutable
class PersonNow {
  const PersonNow._(this.state, this.title, this.note, {this.type});

  /// Works it out from the roster shown to us at [now], Korea's wall clock.
  /// [status] is what the server says of a friend who shows that much but not
  /// the duty behind it.
  factory PersonNow.at(DateTime now, SharedRoster roster, {String? status}) {
    final today = AppUtils.calendarDay(now);
    final minute = now.difference(today).inMinutes;
    final yesterday = roster.typeOn(DutyRoster.dayAfter(today, -1));
    final day = roster.on(today);

    // Yesterday's shift may still be going on.
    for (final (type, before) in [
      (yesterday, _minutesPerDay),
      (day?.type, 0),
    ]) {
      if (type == null || type.isOff || !type.hasTimes) continue;
      final start = type.startMinute! - before;
      final end = start + type.length;
      if (minute < start || minute >= end) continue;
      return type.kind == DutyKind.call
          ? PersonNow._(
              PersonState.working,
              '대기 중',
              '${type.name} · ${DutyWords.clock(end)}까지',
              type: type,
            )
          : PersonNow._(
              PersonState.working,
              '근무 중',
              '${type.name} · ${DutyWords.clock(end)} 퇴근',
              type: type,
            );
    }

    bool isDuring(SleepTime? sleep) =>
        sleep != null && minute >= sleep.start && minute < sleep.end;
    if (roster.sleeps[today] case final sleep? when isDuring(sleep)) {
      return PersonNow._(
        PersonState.sleeping,
        '자는 중',
        '${DutyWords.clock(sleep.end)}까지',
        type: day?.type,
      );
    }

    if (day == null) return _ofStatus(status);
    final type = day.type;
    // Somebody who does not show when they sleep is not said to, but it is no
    // time to write to them either.
    final isAfterNight =
        isDuring(SharedRoster._sleepOn(today, roster.typeOn)) ||
        minute < (day.freeFrom ?? 0);
    if (type.isOff) {
      final freeFrom = day.freeFrom;
      return PersonNow._(
        isAfterNight ? PersonState.sleeping : PersonState.free,
        type.kind == DutyKind.leave ? '휴가' : '쉬는 날',
        switch (freeFrom) {
          final from? when minute < from => '${DutyWords.clock(from)}부터 비어요',
          _? => '나이트 회복일',
          _ when day.isPartial => '하루 중 일부만',
          _ => '오늘 종일',
        },
        type: type,
      );
    }
    if (type.kind == DutyKind.unknown || !type.hasTimes) {
      return PersonNow._(PersonState.unknown, type.name, '시간은 몰라요', type: type);
    }
    final start = type.startMinute!;
    if (minute < start) {
      return PersonNow._(
        isAfterNight ? PersonState.sleeping : PersonState.beforeWork,
        '${type.name} 전',
        type.kind == DutyKind.call
            ? '${DutyWords.clock(start)}부터 대기'
            : '${DutyWords.clock(start)} 출근',
        type: type,
      );
    }
    final end = DutyWords.clock(start + type.length);
    return type.kind == DutyKind.call
        ? PersonNow._(PersonState.free, '대기 끝', '$end에 끝났어요', type: type)
        : PersonNow._(PersonState.free, '퇴근했어요', '$end에 끝났어요', type: type);
  }

  static PersonNow _ofStatus(String? status) => switch (status) {
    'WORKING' => const PersonNow._(PersonState.working, '근무 중', ''),
    'ON_CALL' => const PersonNow._(PersonState.working, '대기 중', ''),
    'SLEEPING' => const PersonNow._(PersonState.sleeping, '자는 중', ''),
    'BEFORE_WORK' => const PersonNow._(PersonState.beforeWork, '출근 전', ''),
    'AFTER_WORK' => const PersonNow._(PersonState.free, '퇴근했어요', ''),
    'DAY_OFF' => const PersonNow._(PersonState.free, '쉬는 날', ''),
    _ => unknown,
  };

  static const unknown = PersonNow._(
    PersonState.unknown,
    '아직 몰라요',
    '근무표가 아직 없어요',
  );

  final PersonState state;
  final String title;

  /// When that ends or what comes next. Empty when the friend shows only the
  /// state itself.
  final String note;

  /// Today's duty, or the one going on, where the friend shows it.
  final DutyType? type;
}
