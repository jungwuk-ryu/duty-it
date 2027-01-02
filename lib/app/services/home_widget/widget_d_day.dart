import 'dart:convert';

import 'package:duty_it/app/core/decor/d_day_count.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// What there is to say of the way to the D-day from a moment on.
@immutable
class WidgetDDayMoment {
  const WidgetDDayMoment({
    required this.at,
    required this.line,
    required this.marks,
  });

  final DateTime at;

  /// `근무 16번`. Empty where the date is all there is.
  final String line;

  /// One letter for each day until then, as [WidgetDDay.markOf] has it. Empty
  /// where there is no roster, or too far to go.
  final String marks;

  bool says(WidgetDDayMoment? other) =>
      line == other?.line && marks == other?.marks;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String().substring(0, 16),
    'line': line,
    if (marks.isNotEmpty) 'marks': marks,
  };
}

/// The file of what stands beside the day.
typedef WidgetDDayPicture = ({Uint8List file, bool isPhoto});

/// What the widget of the D-day gets from the app.
///
/// It counts the days by itself. What there is to do until then is worked out
/// ahead, as it changes with every shift that ends.
@immutable
class WidgetDDay {
  const WidgetDDay({
    required DDay this.dDay,
    this.moments = const [],
    this.picture,
  });

  const WidgetDDay._none() : dDay = null, moments = const [], picture = null;

  /// [roster] is that of a nurse: nobody else has one to count on.
  factory WidgetDDay.of(
    DDay? dDay, {
    required DateTime now,
    required DutyRoster? roster,
    WidgetDDayPicture? picture,
  }) {
    final today = AppUtils.calendarDay(now);
    if (dDay == null || dDay.date.isBefore(today)) return none;
    return WidgetDDay(
      dDay: dDay,
      moments: roster == null ? const [] : _momentsUntil(dDay, today, roster),
      picture: picture,
    );
  }

  static List<WidgetDDayMoment> _momentsUntil(
    DDay dDay,
    DateTime today,
    DutyRoster roster,
  ) {
    final moments = <WidgetDDayMoment>[];
    for (var ahead = 0; ahead < _daysAhead; ahead++) {
      final day = DutyRoster.dayAfter(today, ahead);
      if (!day.isBefore(dDay.date)) break;
      final end = roster.shiftOn(day)?.end;
      for (final at in [
        day,
        // One that goes on beyond midnight is gone by then, along with its day.
        if (end != null && end.isBefore(DutyRoster.dayAfter(day))) end,
      ]) {
        final count = DDayCount.onRoster(dDay, now: at, roster: roster);
        final moment = WidgetDDayMoment(
          at: at,
          line: count.duties,
          marks: count.showsSteps ? count.steps.map(markOf).join() : '',
        );
        if (!moment.says(moments.lastOrNull)) moments.add(moment);
      }
    }
    return moments;
  }

  static const version = 1;

  /// Somebody opens the app again before then. If not, the days still count.
  static const _daysAhead = 62;

  static const none = WidgetDDay._none();

  /// There is none, or it has gone by.
  static const noneTitle = '디데이를 정해 주세요';
  static const noneText = '캘린더에서 날짜 고르기';

  /// Instead of its name, where names are not to be seen.
  static const hiddenName = '디데이';

  final DDay? dDay;

  /// In order.
  final List<WidgetDDayMoment> moments;
  final WidgetDDayPicture? picture;

  /// A shift by the letter of its kind, in capitals until it is over.
  static String markOf(DDayStep step) {
    final letter = switch (step.duty) {
      DutyKind.day => 'd',
      DutyKind.evening => 'e',
      DutyKind.night => 'n',
      _ => 'c',
    };
    return switch (step.kind) {
      DDayStepKind.worked => letter,
      DDayStepKind.work => letter.toUpperCase(),
      DDayStepKind.standby => 's',
      DDayStepKind.off => 'o',
      _ => '-',
    };
  }

  String name({bool hidesNames = false}) => switch (dDay) {
    _ when hidesNames => hiddenName,
    DDay(name: '', :final date) => DutyWords.date(date),
    DDay(:final name) => name,
    null => noneTitle,
  };

  /// `D-25`, or `D-DAY` on the day itself. Null once it has gone by.
  String? figure(DateTime now) {
    final left = dDay?.date.difference(AppUtils.calendarDay(now)).inDays;
    return switch (left) {
      null || < 0 => null,
      0 => 'D-DAY',
      final left => 'D-$left',
    };
  }

  WidgetDDayMoment? momentAt(DateTime now) {
    // What was worked out ends before the day does, or long before it.
    final last = dDay?.date;
    if (last == null || !AppUtils.calendarDay(now).isBefore(last)) return null;
    final moment = moments.reversed
        .where((moment) => !moment.at.isAfter(now))
        .firstOrNull;
    final limit = moments.firstOrNull?.at.add(const Duration(days: _daysAhead));
    return limit == null || now.isBefore(limit) ? moment : null;
  }

  /// `근무 16번`, or the date itself.
  String line(DateTime now) => switch (momentAt(now)?.line) {
    final line? when line.isNotEmpty => line,
    _ => DutyWords.dateWithWeekday(dDay!.date),
  };

  Map<String, Object?> toJson() => {
    'version': version,
    if (dDay case final dDay?) ...{
      'date': AppUtils.formatIsoDate(dDay.date),
      'name': name(),
      if (moments.isNotEmpty) ...{
        'moments': [for (final moment in moments) moment.toJson()],
        'until': AppUtils.formatIsoDate(
          DutyRoster.dayAfter(moments.first.at, _daysAhead),
        ),
      },
      if (picture case (:final file, :final isPhoto)) ...{
        'picture': base64Encode(file),
        'isPhoto': isPhoto,
      },
    },
    'title': noneTitle,
    'text': noneText,
  };
}
