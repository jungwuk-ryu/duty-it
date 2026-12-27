import 'package:duty_it/app/core/utils/app_utils.dart';

/// The days something is looked for in, the first and the last with them. It
/// is open at an end that is null.
typedef DaySpan = ({DateTime? from, DateTime? to});

extension DaySpanWords on DaySpan {
  static const DaySpan anyDay = (from: null, to: null);

  bool get isAnyDay => from == null && to == null;

  /// How one says it on [today]: `1월`, `1월~3월`, `1월 10일~20일`, `오늘`,
  /// `1월 10일 이후`, `1월 20일까지`. Null while any day will do.
  String? words({required DateTime today}) {
    // A month by its name alone is the one within a year from now.
    final saysYear = [from, to].nonNulls.any((day) {
      final months = _monthNumber(day) - _monthNumber(today);
      return months < 0 || months >= 12;
    });
    String month(DateTime day, {DateTime? after}) => [
      if (saysYear && day.year != after?.year) '${day.year}년',
      '${day.month}월',
    ].join(' ');
    String date(DateTime day, {DateTime? after}) => [
      if (after == null || _monthNumber(day) != _monthNumber(after))
        month(day, after: after),
      '${day.day}일',
    ].join(' ');
    String near(DateTime day) =>
        switch (AppUtils.calendarDay(day)
            .difference(AppUtils.calendarDay(today))
            .inDays) {
          0 => '오늘',
          1 => '내일',
          _ => date(day),
        };

    return switch ((from, to)) {
      (null, null) => null,
      (final from?, null) => '${near(from)} 이후',
      (null, final to?) => '${near(to)}까지',
      (final from?, final to?) when AppUtils.isSameDay(from, to) => near(from),
      (final from?, final to?)
          when from.day == 1 &&
              AppUtils.isSameDay(to, AppUtils.endOfMonth(to)) =>
        _monthNumber(from) == _monthNumber(to)
            ? month(from)
            : '${month(from)}~${month(to, after: from)}',
      (final from?, final to?) => '${date(from)}~${date(to, after: from)}',
    };
  }

  static int _monthNumber(DateTime day) => day.year * 12 + day.month;
}

/// A period filled in by whole months, each as the day it begins with.
extension DaySpanMonths on DaySpan {
  /// [count] months from the one that [today] is in.
  static List<DateTime> ahead(DateTime today, int count) => [
    for (var i = 0; i < count; i++) DateTime(today.year, today.month + i),
  ];

  /// Those of [months] it has every day of.
  Set<DateTime> covered(Iterable<DateTime> months) => {
    for (final month in months)
      if (!isAnyDay &&
          !(from?.isAfter(month) ?? false) &&
          !(to?.isBefore(AppUtils.endOfMonth(month)) ?? false))
        month,
  };

  /// With [month], one of [months], taken in or out. What lies between it and
  /// the others comes along, since a period has no gaps.
  DaySpan togglingMonth(DateTime month, Iterable<DateTime> months) {
    final DaySpan only = (from: month, to: AppUtils.endOfMonth(month));
    final covered = this.covered(months).toList()..sort();
    if (covered.isEmpty) return only;
    if (!covered.contains(month)) {
      return (
        from: from == null || from!.isBefore(month) ? from : month,
        to: to == null || to!.isAfter(only.to!) ? to : only.to,
      );
    }
    if (covered.length == 1) return DaySpanWords.anyDay;
    if (month == covered.first) {
      return (from: DateTime(month.year, month.month + 1), to: to);
    }
    if (month == covered.last) {
      return (from: from, to: DateTime(month.year, month.month, 0));
    }
    return only;
  }
}
