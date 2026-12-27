import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// Korea's midnight of `2026-12-08`.
DateTime dutyDate(String iso) => DateTime.parse('${iso}T00:00:00Z');

/// Korea's wall clock at `2026-12-08 07:30`.
DateTime dutyTime(String iso) =>
    DateTime.parse('${iso.replaceFirst(' ', 'T')}:00Z');

/// A roster from [first] on: one type id per day, `-` where nothing was
/// entered. [written] adds what was put down for a day, by its date.
DutyRoster dutyRoster(
  String first,
  String ids, {
  List<DutyType> types = const [],
  Map<String, DutyDay> written = const {},
}) {
  final days = <DateTime, DutyDay>{};
  for (final (index, id) in ids.trim().split(RegExp(r'\s+')).indexed) {
    if (id == '-') continue;
    days[DutyRoster.dayAfter(dutyDate(first), index)] = DutyDay(typeId: id);
  }
  for (final MapEntry(:key, value: day) in written.entries) {
    days[dutyDate(key)] = DutyDay(
      typeId: day.typeId ?? days[dutyDate(key)]?.typeId,
      overtimeMinutes: day.overtimeMinutes,
      mealSkipped: day.mealSkipped,
      wishedOff: day.wishedOff,
      callOuts: day.callOuts,
    );
  }
  return DutyRoster(types: {for (final t in types) t.id: t}, days: days);
}
