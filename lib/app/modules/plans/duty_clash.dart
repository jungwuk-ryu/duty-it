import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:flutter/foundation.dart';

/// Something one means to go to while there is a duty in its way.
@immutable
class DutyClash {
  const DutyClash({
    required this.entry,
    required this.plan,
    required this.type,
    required this.day,
    required this.words,
    this.isAtWork = true,
  });

  final CalendarEntry entry;

  /// When it is.
  final Plan plan;

  /// The duty in its way.
  final DutyType type;

  /// The day of the calendar to look at for it.
  final DateTime day;

  /// `데이 근무와 겹쳐요`
  final String words;

  /// Whether they work then, or are on the way there. Else they would sleep
  /// after a night, or may be called in.
  final bool isAtWork;

  /// Tells it from the others. Moved to another day, or with another duty
  /// there, it is a new one; the dates of what repeats are all the same.
  String get key {
    final CalendarEntry(:event, :planId, :deviceSeriesId, :deviceEventId) =
        entry;
    final (id, date) = switch (deviceSeriesId) {
      final series? => (series, null),
      null => (event?.id ?? planId ?? deviceEventId, plan.day),
    };
    return [
      entry.type.name,
      id,
      if (date != null) AppUtils.formatIsoDate(date),
      type.id,
    ].join('|');
  }

  /// [clashes] by what they are and what is in their way, the first to come
  /// first: a class every week is one thing, and so is an event that is in the
  /// phone's calendar as well.
  static List<List<DutyClash>> grouped(Iterable<DutyClash> clashes) {
    final groups = <(String, String), List<DutyClash>>{};
    final sorted = [...clashes]
      ..sort((a, b) => a.plan.from.compareTo(b.plan.from));
    for (final clash in sorted) {
      (groups[(clash.entry.title.trim(), clash.words)] ??= []).add(clash);
    }
    return groups.values.toList();
  }
}
