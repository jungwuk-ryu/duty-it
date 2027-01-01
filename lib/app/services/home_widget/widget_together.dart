import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Two balls that overlap, mine and a friend's: each from its light side to
/// its dark one.
typedef TogetherColors = ({(Color, Color) mine, (Color, Color) theirs});

/// A day to come that friends and I have all of off.
@immutable
class WidgetTogetherDay {
  const WidgetTogetherDay({
    required this.day,
    required this.until,
    required this.names,
  });

  /// At UTC midnight.
  final DateTime day;

  /// So late on the day itself, little is left of it to spend together.
  final DateTime until;

  final List<String> names;

  /// `내일 · 목요일`, `D-4 · 월요일`.
  String heading(DateTime now) {
    final daysLeft = day.difference(AppUtils.calendarDay(now)).inDays;
    return '${WidgetDayText.relative(daysLeft)} · '
        '${AppUtils.weekDay2Text(day.weekday)}요일';
  }

  /// Two of them fit in a small widget, or one and how many more. The last
  /// words go to the next line together.
  String text({bool hidesNames = false}) {
    final who = hidesNames
        ? '친구${names.length == 1 ? '와' : ' ${names.length}명과'}'
        : '${FriendWords.names(names, most: 2)}과';
    return '$who 같이\u00A0쉬어요';
  }

  /// Whoever it is in the ring over the clock of a locked phone.
  String short({bool hidesNames = false}) {
    if (hidesNames) return '친구${names.length == 1 ? '' : ' ${names.length}'}';
    final more = names.length - 1;
    return '${FriendFace.shortOf(names.first)}${more == 0 ? '' : ' +$more'}';
  }

  TogetherColors get colors => WidgetTogether.colorsWith(names.first);

  Map<String, Object?> toJson() => {
    'day': AppUtils.formatIsoDate(day),
    'until': until.toIso8601String().substring(0, 16),
    'text': text(),
    'hiddenText': text(hidesNames: true),
    'short': short(),
    'hiddenShort': short(hidesNames: true),
    'colors': WidgetTogether._codesOf(colors),
  };
}

/// What the widget of the days off with friends gets from the app.
///
/// It holds all there are to come, so that the widget goes on to the next one
/// by itself. Friends show their duties to an account: the file goes with it,
/// unlike that of one's own roster.
@immutable
class WidgetTogether {
  const WidgetTogether({
    this.days = const [],
    required this.title,
    required this.text,
    this.friend,
  });

  /// Looks at the days from that of [now] on, by Korea's wall clock.
  factory WidgetTogether.of({
    required DateTime now,
    required DutyRoster roster,
    required List<Friend> friends,
    required Map<int, SharedRoster> rosters,
  }) {
    if (friends.isEmpty) return nobody;
    final today = AppUtils.calendarDay(now);
    // From the first minute of today, not from now on: the widget tells by
    // itself how much of the day is left.
    final together = Together(now: today, roster: roster, rosters: rosters);
    final last = roster.lastDay ?? today;
    final days = <WidgetTogetherDay>[];
    for (
      var day = today;
      !day.isAfter(last) && days.length < _most;
      day = DutyRoster.dayAfter(day)
    ) {
      final off = together.meetingOn(day, friends).whole;
      if (off.isEmpty) continue;
      final end = [
        for (final friend in off) together.on(day, [friend.id]).time!.until,
      ].reduce(math.max);
      days.add(
        WidgetTogetherDay(
          day: day,
          until: day.add(Duration(minutes: end) - _worthwhile),
          names: [for (final friend in off) friend.name],
        ),
      );
    }
    final knowsMine = !last.isBefore(DutyRoster.dayAfter(today));
    return WidgetTogether(
      days: days,
      title: knowsMine ? '아직 같이 쉬는 날이 없어요' : '근무표를 넣어 주세요',
      text: knowsMine ? '근무표가 나오면 찾아 드려요' : '같이 쉬는 날을 찾아 드려요',
      friend: friends.first.name,
    );
  }

  static const version = 1;

  /// So many days are more than there will be until the app is opened again.
  static const _most = 40;

  /// With less left of today, the next day is the one to look forward to.
  static const _worthwhile = Duration(hours: 6);

  /// Nobody is there to have a day off with, or nobody is signed in.
  static const nobody = WidgetTogether(
    title: '친구를 추가해 주세요',
    text: '같이 쉬는 날이 여기 보여요',
  );

  /// In order.
  final List<WidgetTogetherDay> days;

  /// What it says once there is no day left, and more about it.
  final String title;
  final String text;

  /// Whose color stands beside mine meanwhile, if there is anybody.
  final String? friend;

  WidgetTogetherDay? next(DateTime now) =>
      days.where((day) => now.isBefore(day.until)).firstOrNull;

  /// Mine is the red of the app, or the yellow of the sun beside a friend
  /// whose own color is a red as well.
  static TogetherColors colorsWith(String friend) {
    final theirs = FriendFace.toneOf(friend);
    final light = theirs.$1;
    final isRed =
        light.r > .59 && light.r - light.g > .27 && light.r - light.b > .2;
    return (
      mine: isRed
          ? const (Color(0xFFFFC24B), Color(0xFFEE8E1F))
          : const (Color(0xFFEE7468), Color(0xFFBE362D)),
      theirs: theirs,
    );
  }

  static List<int> _codesOf(TogetherColors colors) => [
    for (final color in [
      colors.mine.$1,
      colors.mine.$2,
      colors.theirs.$1,
      colors.theirs.$2,
    ])
      color.toARGB32() & 0xFFFFFF,
  ];

  Map<String, Object?> toJson() => {
    'version': version,
    'days': [for (final day in days) day.toJson()],
    'title': title,
    'text': text,
    if (friend case final friend?) 'colors': _codesOf(colorsWith(friend)),
  };
}
