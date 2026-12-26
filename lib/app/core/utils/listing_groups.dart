import 'package:duty_it/app/core/utils/app_utils.dart';

/// The stretches a sorted list falls into: the days its postings came in, or
/// how soon they close.
abstract final class ListingGroups {
  /// `오늘 들어온 공고`, `어제 들어온 공고`, `12월 20일 일요일`. Both days are
  /// Korea's, held at midnight UTC.
  static String cameIn(
    DateTime day, {
    required DateTime today,
    required String what,
  }) => switch (day.difference(today).inDays) {
    >= 0 => '오늘 $what',
    -1 => '어제 $what',
    _ => [
      if (day.year != today.year) '${day.year}년',
      '${day.month}월 ${day.day}일',
      '${AppUtils.weekDay2Text(day.weekday)}요일',
    ].join(' '),
  };

  static String closes(int daysLeft) => switch (daysLeft) {
    <= 0 => '오늘 마감',
    1 => '내일 마감',
    <= 7 => '일주일 안에 마감',
    _ => '그 뒤에 마감',
  };
}
