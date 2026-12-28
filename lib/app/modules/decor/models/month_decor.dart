import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';

/// What the weeks of a month have to know of what lies on them: where a tape
/// needs room, where the date makes way for an item, and how both are read
/// out.
class MonthDecor {
  MonthDecor(this._decor, this._month);

  final Decor _decor;
  final DateTime _month;

  /// The days a tape of this month starts on. One that a later version of the
  /// app put there is left alone.
  late final _tapes = {
    for (final MapEntry(key: day, value: tape) in _decor.tapes.entries)
      if (_contains(day) && tape.pattern != null) day: tape,
  };

  late final _sundays = {
    for (final day in _tapes.keys) DutyRoster.dayAfter(day, -(day.weekday % 7)),
  };

  bool _contains(DateTime day) =>
      day.year == _month.year && day.month == _month.month;

  bool hasTape(DateTime sunday) => _sundays.contains(sunday);

  /// What the month is higher by.
  double heightAt(double scale) => _sundays.length * DecorGrid.tapeRoom * scale;

  bool hasItem(DateTime day) =>
      _contains(day) && DecorItem.byId(_decor.items[day]) != null;

  /// What is on [day], in words.
  List<String> spokenOn(DateTime day) {
    if (!_contains(day)) return const [];
    return [
      if (DecorItem.byId(_decor.items[day]) case final item?) '${item.name} 놓음',
      if (_tapes[day] case final tape? when tape.text.isNotEmpty)
        '${tape.isMemo ? '메모' : '테이프'} ${tape.text}',
    ];
  }
}
