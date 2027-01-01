import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// A month's numbers as someone would say them.
abstract final class DutyMonthWords {
  /// `나이트 6번은 평소만큼이고, 쉬는 날 11일은 평소보다 1일 많아요`. Only a
  /// month that is all there is held against others: half of one always has
  /// fewer nights.
  static String headline(
    DutyMonthSummary month,
    DutyMonthReference? reference,
  ) {
    final nights = month.countOfKind(DutyKind.night);
    final rest = month.restDays;
    if (reference == null || !month.isComplete) {
      return '나이트 $nights번, 쉬는 날 $rest일이에요';
    }
    return '나이트 $nights번은 '
        '${_against(nights - reference.shifts(DutyKind.night), '번', reference, last: false)}, '
        '쉬는 날 $rest일은 '
        '${_against(rest - reference.restDays, '일', reference, last: true)}';
  }

  static String _against(
    double difference,
    String unit,
    DutyMonthReference reference, {
    required bool last,
  }) {
    final isAverage = reference.previousMonth == null;
    final what = isAverage ? '평소' : '지난달';
    // Averages are never even: less than a day more is as much as usual.
    if (difference.abs() < .75) {
      if (isAverage) return '$what만큼이${last ? '에요' : '고'}';
      return '$what과 같${last ? '아요' : '고'}';
    }
    final amount = difference.abs().round();
    final (more, end) = difference > 0
        ? ('많', last ? '아요' : '고')
        : ('적', last ? '어요' : '고');
    return '$what보다 $amount$unit $more$end';
  }
}
