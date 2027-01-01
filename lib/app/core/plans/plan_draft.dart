import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_sentence.dart';
import 'package:flutter/foundation.dart';

/// An appointment while it is being written down: the words, and what was
/// picked by hand. Whichever says something last is right, so that a day
/// typed anew takes the place of one that was tapped, and the other way round.
@immutable
class PlanDraft {
  const PlanDraft._({
    required this.today,
    required this.opened,
    required this.text,
    required this._read,
    this._day,
    this._time,
    this._nights,
  });

  /// Begins with the day it was [opened] for.
  factory PlanDraft.on(DateTime opened, {required DateTime today}) =>
      PlanDraft._(
        today: today,
        opened: opened,
        text: '',
        read: const PlanSentence(title: ''),
      );

  /// Goes on from [plan], to change it.
  factory PlanDraft.of(Plan plan, {required DateTime today}) => PlanDraft._(
    today: today,
    opened: plan.day,
    text: plan.title,
    // The name stands as it is, whatever it may look like.
    read: PlanSentence(title: plan.title),
    time: (start: plan.start, end: plan.end),
    nights: plan.nights,
  );

  final DateTime today;
  final DateTime opened;

  /// What was typed.
  final String text;
  final PlanSentence _read;

  /// What was picked, null for what the words say.
  final DateTime? _day;
  final ({int? start, int? end})? _time;
  final int? _nights;

  static const _minutesPerDay = 24 * 60;

  /// The words mean one day of many.
  bool get repeats => _read.repeats;

  /// The other half of the day for an hour that may be in either, unless the
  /// time was picked. Null where it is clear.
  int? get otherHalf => switch (_read.start) {
    final start? when _time == null && _read.isEitherHalf => _turned(start),
    _ => null,
  };

  static int _turned(int minute) =>
      (minute + _minutesPerDay ~/ 2) % _minutesPerDay;

  PlanDraft write(String text) {
    final read = PlanSentence.read(text, today: today, month: opened);
    // What was picked before holds until the words say something else.
    final saysDay = read.day != null && read.day != _read.day;
    final saysTime =
        (read.start != null || read.isAllDay) &&
        (read.start != _read.start ||
            read.end != _read.end ||
            read.isAllDay != _read.isAllDay);
    final saysNights = read.nights != null && read.nights != _read.nights;
    return PlanDraft._(
      today: today,
      opened: opened,
      text: text,
      read: read,
      day: saysDay ? null : _day,
      time: saysTime ? null : _time,
      nights: saysNights ? null : _nights,
    );
  }

  PlanDraft _with({
    DateTime? day,
    ({int? start, int? end})? time,
    int? nights,
  }) => PlanDraft._(
    today: today,
    opened: opened,
    text: text,
    read: _read,
    day: day ?? _day,
    time: time ?? _time,
    nights: nights ?? _nights,
  );

  PlanDraft onDay(DateTime day) => _with(day: day);

  /// From [start] to [end] where that is known, or for the whole day with
  /// null.
  PlanDraft at(int? start, {int? end}) => _with(time: (start: start, end: end));

  PlanDraft lasting(int nights) =>
      _with(nights: nights.clamp(0, Plan.maxNights));

  /// What it comes to so far. An hour that may be in either half of the day
  /// is in the other one where [collides] says that the likelier one cannot
  /// be meant.
  Plan plan({bool Function(Plan plan)? collides}) {
    var start = _time == null ? _read.start : _time.start;
    var end = _time == null ? _read.end : _time.end;
    if (_time == null && _read.isAllDay) start = end = null;
    var day = _day ?? _read.day ?? opened;
    var nights = _nights ?? _read.nights ?? 0;
    // ‘24일 밤 12시’ is the beginning of the 25th. The last day stays.
    if (start != null && start >= _minutesPerDay) {
      day = DutyRoster.dayAfter(day);
      start -= _minutesPerDay;
      if (nights > 0) {
        nights--;
      } else if (end != null) {
        end -= _minutesPerDay;
      }
    }
    final plan = Plan(
      title: _read.title,
      day: day,
      nights: nights,
      start: start,
      end: _isAfter(start, end, nights) ? end : null,
    );
    final otherHalf = this.otherHalf;
    if (otherHalf == null || end != null || collides == null) return plan;
    final other = Plan(
      title: plan.title,
      day: plan.day,
      nights: plan.nights,
      start: otherHalf,
    );
    return collides(plan) && !collides(other) ? other : plan;
  }

  static bool _isAfter(int? start, int? end, int nights) =>
      start != null && end != null && (nights > 0 || end > start);

  @override
  bool operator ==(Object other) =>
      other is PlanDraft &&
      other.today == today &&
      other.opened == opened &&
      other.text == text &&
      other._read == _read &&
      other._day == _day &&
      other._time == _time &&
      other._nights == _nights;

  @override
  int get hashCode =>
      Object.hash(today, opened, text, _read, _day, _time, _nights);
}
