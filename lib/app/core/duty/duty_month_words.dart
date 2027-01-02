import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// A month's numbers as someone would say them.
abstract final class DutyMonthWords {
  /// `나이트 6번 · 평소만큼, 쉬는 날 11일 · 평소보다 1일 많음`. Only a month that
  /// is all there is held against others: half of one always has fewer nights.
  static String headline(
    DutyMonthSummary month,
    DutyMonthReference? reference,
  ) {
    final nights = month.countOfKind(DutyKind.night);
    final rest = month.restDays;
    final plain = '나이트 $nights번, 쉬는 날 $rest일';
    if (reference == null || !month.isComplete) return plain;
    final first = _against(
      nights - reference.shifts(DutyKind.night),
      '번',
      reference,
    );
    final second = _against(rest - reference.restDays, '일', reference);
    return first == second
        ? '$plain\n둘 다 $first'
        : '나이트 $nights번, $first\n쉬는 날 $rest일, $second';
  }

  static String _against(
    double difference,
    String unit,
    DutyMonthReference reference,
  ) {
    final isAverage = reference.previousMonth == null;
    final what = isAverage ? '평소' : '지난달';
    // Averages are never even: less than a day more is as much as usual.
    if (difference.abs() < .75) return isAverage ? '$what만큼' : '$what과 같음';
    final amount = difference.abs().round();
    return '$what보다 $amount$unit ${difference > 0 ? '많음' : '적음'}';
  }
}
