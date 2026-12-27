import 'package:duty_it/app/core/duty/duty_payslip.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';

/// Holds what was typed off a payslip against the roster, and puts the
/// differences into words to ask about.
class DutyPayslipCheck {
  const DutyPayslipCheck(this.slip, this.month, this.typed);

  final DutyPayslip slip;

  /// The month the pay is of.
  final DateTime month;

  /// By the name of each [PayslipItem].
  final Map<String, String> typed;

  static final _number = RegExp(r'^\d{1,3}(\.\d{0,2})?$');

  String _textOf(PayslipItem item) =>
      (typed[item.name] ?? '').trim().replaceAll(',', '.');

  bool isEmpty(PayslipItem item) => _textOf(item).isEmpty;

  /// The number on the slip, null when there is none to read.
  double? onSlip(PayslipItem item) {
    final text = _textOf(item);
    return _number.hasMatch(text) ? double.parse(text) : null;
  }

  /// How much more the slip has than the roster, null when nothing is typed.
  double? difference(PayslipItem item) {
    final value = onSlip(item);
    return value == null ? null : slip.differenceFrom(item, value);
  }

  List<PayslipItem> get different => [
    for (final item in PayslipItem.values)
      if ((difference(item) ?? 0) != 0) item,
  ];

  /// `6`, `48.5`: two places at most.
  static String number(double value) {
    final text = value.toStringAsFixed(2);
    return text.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// `나이트 1–3, 7일`: the days behind a number, the month named where the
  /// period runs over two.
  String daysOf(PayslipItem item) {
    final days = slip.days[item]!;
    if (days.isEmpty) return '';
    if (slip.from.month == slip.to.month) return DutyWords.dayList(days);
    return [
      for (final month in {slip.from.month, slip.to.month})
        if (days.where((day) => day.month == month) case final own
            when own.isNotEmpty)
          '$month월 ${DutyWords.dayList(own)}',
    ].join(', ');
  }

  String get period => DutyWords.span(slip.from, slip.to, withMonth: true);

  /// What to send to those who do the pay. It asks, and names the days.
  String get question => [
    '${month.month}월 급여($period 근무분) 확인 부탁드립니다.',
    for (final item in different)
      '· ${item.label}: 제 기록 ${number(slip.values[item]!)}${item.unit}'
          '${daysOf(item).isEmpty ? '' : ' (${daysOf(item)})'}, '
          '명세서 ${number(onSlip(item)!)}${item.unit}',
  ].join('\n');
}
