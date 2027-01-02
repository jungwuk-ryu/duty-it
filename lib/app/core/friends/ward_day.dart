import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// Those who have the same duty on a day.
@immutable
class WardShift {
  const WardShift(this.type, this.people);

  final DutyType type;
  final List<WardPerson> people;

  /// Whether they are at work at [now], when it began on [day].
  bool isOnAt(DateTime now, {required DateTime day}) {
    if (!type.hasTimes) return false;
    final start = day.add(Duration(minutes: type.startMinute!));
    return !now.isBefore(start) &&
        now.isBefore(start.add(Duration(minutes: type.length)));
  }
}

/// Who of the ward works when on one day.
@immutable
class WardDay {
  const WardDay({
    required this.day,
    this.shifts = const [],
    this.off = const [],
    this.elsewhere = const [],
    this.unknown = const [],
    this.mine,
    this.isMineElsewhere = false,
    this.withMe = const [],
  });

  /// Tells [people] apart by what they do on [day]. I am the member [me].
  factory WardDay.of(
    DateTime day,
    Iterable<WardPerson> people, {
    required int me,
  }) {
    final off = <WardPerson>[];
    final elsewhere = <WardPerson>[];
    final unknown = <WardPerson>[];
    final byHours = <Object, List<(WardPerson, DutyType)>>{};
    DutyType? mine;
    for (final person in people) {
      final type = person.roster.typeOn(day);
      if (person.memberId == me) mine = type;
      if (type == null) {
        unknown.add(person);
      } else if (type.isOff) {
        off.add(person);
      } else if (person.elsewhere.contains(day)) {
        elsewhere.add(person);
      } else {
        (byHours[_keyOf(type)] ??= []).add((person, type));
      }
    }
    final shifts = [
      for (final people in byHours.values)
        WardShift(
          people
                  .where((it) => it.$1.memberId == me)
                  .map((it) => it.$2)
                  .firstOrNull ??
              _mostOf(people.map((it) => it.$2)),
          [for (final (person, _) in people) person],
        ),
    ]..sort((a, b) => _placeOf(a.type).compareTo(_placeOf(b.type)));
    return WardDay(
      day: day,
      shifts: shifts,
      off: off,
      elsewhere: elsewhere,
      unknown: unknown,
      mine: mine,
      isMineElsewhere: elsewhere.any((person) => person.memberId == me),
      withMe: [
        for (final shift in shifts)
          if (shift.people.any((person) => person.memberId == me))
            for (final person in shift.people)
              if (person.memberId != me) person,
      ],
    );
  }

  final DateTime day;

  /// In the order they begin, what is no shift after them.
  final List<WardShift> shifts;

  /// Everybody who has the day off. For what is their own business.
  final List<WardPerson> off;

  /// Those at work on another ward of theirs.
  final List<WardPerson> elsewhere;

  /// Those of whom nothing is known on this day.
  final List<WardPerson> unknown;

  /// My own duty, null where there is none yet.
  final DutyType? mine;

  /// I have it on another ward.
  final bool isMineElsewhere;

  /// Those who have the same shift as I do, here.
  final List<WardPerson> withMe;

  bool get isEmpty => shifts.isEmpty && off.isEmpty && elsewhere.isEmpty;

  /// Whether the day has gone by at [now].
  bool isPastAt(DateTime now) =>
      !now.isBefore(DateTime.utc(day.year, day.month, day.day + 1));

  /// Whether what I had to do on it is over at [now]: a shift ends before the
  /// day does, or after it.
  bool isOverAt(DateTime now) => switch (mine) {
    final mine? when mine.isShift && mine.hasTimes => !now.isBefore(
      day.add(Duration(minutes: mine.startMinute! + mine.length)),
    ),
    _ => isPastAt(now),
  };

  /// The day whose people are at work at [now]. Until seven in the morning
  /// those are the ones who came the evening before.
  static DateTime at(DateTime now) {
    final today = AppUtils.calendarDay(now);
    return now.hour < 7
        ? DateTime.utc(today.year, today.month, today.day - 1)
        : today;
  }

  /// Some call the same hours D and others 데, so those count.
  static Object _keyOf(DutyType type) => type.hasTimes
      ? (type.kind, type.startMinute, type.endMinute)
      : (type.kind, type.letter);

  static DutyType _mostOf(Iterable<DutyType> types) {
    final counts = <(String, String), int>{};
    for (final type in types) {
      counts.update(
        (type.letter, type.name),
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final (letter, name) = counts.entries
        .reduce((most, next) => next.value > most.value ? next : most)
        .key;
    return types.firstWhere((it) => it.letter == letter && it.name == name);
  }

  static int _placeOf(DutyType type) =>
      switch (type.kind) {
        DutyKind.day || DutyKind.evening || DutyKind.night => 0,
        _ => 10000,
      } +
      (type.startMinute ?? 2000) +
      type.kind.index;
}
