import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// What comes after applying for a job, in the order it comes.
enum SelectionStep {
  documentResult('서류 발표', '발표'),
  interview('면접', '면접'),
  finalResult('최종 발표', '최종');

  const SelectionStep(this.label, this.shortLabel);

  final String label;

  /// What a day of the month has room for.
  final String shortLabel;
}

/// When a step takes place: on one day, or over the days from [first] to
/// [last], of which each candidate has one.
@immutable
class SelectionDays {
  const SelectionDays(this.first, [DateTime? last]) : last = last ?? first;

  final DateTime first;
  final DateTime last;

  bool get isOneDay => first == last;

  bool covers(DateTime day) => !day.isBefore(first) && !day.isAfter(last);

  @override
  bool operator ==(Object other) =>
      other is SelectionDays && other.first == first && other.last == last;

  @override
  int get hashCode => Object.hash(first, last);
}

/// The days of each step, as far as they are known: those a posting tells of,
/// or those somebody goes by.
@immutable
class SelectionSchedule {
  const SelectionSchedule(this._days);

  factory SelectionSchedule.fromJson(Map<String, dynamic> json) {
    final days = <SelectionStep, SelectionDays>{};
    for (final step in SelectionStep.values) {
      final first = _day(json[keyOf(step)]);
      if (first == null) continue;
      final last = step == SelectionStep.interview ? _day(json[_until]) : null;
      days[step] = SelectionDays(
        first,
        last == null || last.isBefore(first) ? first : last,
      );
    }
    return SelectionSchedule(days);
  }

  static const none = SelectionSchedule({});

  /// Interviews alone can take more than a day.
  static const _until = 'interviewUntil';

  static String keyOf(SelectionStep step) => '${step.name}On';

  final Map<SelectionStep, SelectionDays> _days;

  SelectionDays? operator [](SelectionStep step) => _days[step];

  bool get isEmpty => _days.isEmpty;

  /// The same with [step] on other days, or on none that is known.
  SelectionSchedule on(SelectionStep step, SelectionDays? days) =>
      SelectionSchedule({
        for (final MapEntry(key: other, value: its) in _days.entries)
          if (other != step) other: its,
        step: ?days,
      });

  /// The same, with the days of [other] for the steps this says nothing of.
  SelectionSchedule or(SelectionSchedule other) =>
      SelectionSchedule({...other._days, ..._days});

  Map<String, dynamic> toJson() => {
    for (final step in SelectionStep.values) ...fieldsOf(step),
  };

  /// What [step] is written as.
  Map<String, dynamic> fieldsOf(SelectionStep step) {
    final days = _days[step];
    return {
      keyOf(step): days == null ? null : AppUtils.formatIsoDate(days.first),
      if (step == SelectionStep.interview)
        _until: days == null || days.isOneDay
            ? null
            : AppUtils.formatIsoDate(days.last),
    };
  }

  static DateTime? _day(Object? iso) =>
      iso is String ? DateTime.tryParse('${iso}T00:00:00Z') : null;

  @override
  bool operator ==(Object other) =>
      other is SelectionSchedule && mapEquals(other._days, _days);

  @override
  int get hashCode =>
      Object.hashAll([for (final step in SelectionStep.values) _days[step]]);
}
