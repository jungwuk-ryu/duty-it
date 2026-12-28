import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Part of a day somebody has for others, in minutes from its midnight.
@immutable
class FreeTime {
  const FreeTime(this.from, this.until, {this.isWholeDay = false});

  final int from;
  final int until;

  /// They have the day off, and are not sleeping off a night either.
  final bool isWholeDay;

  int get length => until - from;

  /// What is left of it beside [other], null when the two do not touch.
  FreeTime? meet(FreeTime other) {
    final start = math.max(from, other.from);
    final end = math.min(until, other.until);
    if (end <= start) return null;
    return FreeTime(start, end, isWholeDay: isWholeDay && other.isWholeDay);
  }

  @override
  bool operator ==(Object other) =>
      other is FreeTime &&
      other.from == from &&
      other.until == until &&
      other.isWholeDay == isWholeDay;

  @override
  int get hashCode => Object.hash(from, until, isWholeDay);

  @override
  String toString() => 'FreeTime($from–$until${isWholeDay ? ', whole' : ''})';
}

/// What a roster says of somebody's day: the time they have, none, or nothing
/// at all, where the duty of that day is not known.
@immutable
class Freedom {
  const Freedom(FreeTime this.time) : isKnown = true;
  const Freedom._none() : isKnown = true, time = null;
  const Freedom._unknown() : isKnown = false, time = null;

  static const none = Freedom._none();
  static const unknown = Freedom._unknown();

  final bool isKnown;
  final FreeTime? time;

  /// Shorter than this is no time to meet in.
  static const _worthwhile = 150;

  /// Less will do for today, when one is already up and about.
  static const _worthwhileToday = 120;

  /// The time everybody has at once. [fromNow] is the minute it is, for today.
  ///
  /// One person who has no time settles it, whatever is not known of others.
  static Freedom ofAll(Iterable<Freedom> people, {int? fromNow}) {
    if (people.any((person) => person.isKnown && person.time == null)) {
      return none;
    }
    if (people.isEmpty || people.any((person) => !person.isKnown)) {
      return unknown;
    }
    FreeTime? common;
    for (final person in people) {
      common = common == null ? person.time : common.meet(person.time!);
      if (common == null) return none;
    }
    if (fromNow != null && fromNow > common!.from) {
      if (common.until <= fromNow) return none;
      common = FreeTime(fromNow, common.until, isWholeDay: common.isWholeDay);
    }
    final least = fromNow == null ? _worthwhile : _worthwhileToday;
    return common!.length < least ? none : Freedom(common);
  }

  @override
  bool operator ==(Object other) =>
      other is Freedom && other.isKnown == isKnown && other.time == time;

  @override
  int get hashCode => Object.hash(isKnown, time);

  @override
  String toString() => isKnown ? 'Freedom(${time ?? 'none'})' : 'Freedom(?)';
}
