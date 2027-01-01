import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/plans/plan.dart';

/// How the days and hours of an appointment read in Korean. They are told as
/// people say them (저녁 7시), unlike those of a duty (19:00).
abstract final class PlanWords {
  /// `저녁 7시`, `오전 9시 30분`, `0시`, from minutes after midnight.
  static String clock(int minute) {
    final hour = minute ~/ 60 % 24;
    final rest = minute % 60;
    final part = switch (hour) {
      0 => '',
      < 6 => '새벽 ',
      < 12 => '오전 ',
      12 => '낮 ',
      < 18 => '오후 ',
      < 21 => '저녁 ',
      _ => '밤 ',
    };
    final spoken = hour > 12 ? hour - 12 : hour;
    return '$part$spoken시${rest == 0 ? '' : ' $rest분'}';
  }

  /// `하루`, `1박 2일`.
  static String length(int nights) =>
      nights == 0 ? '하루' : '$nights박 ${nights + 1}일';

  /// `12월 24일 (목)`, `12월 24일 (목) – 26일 (토)`, with the year where it is
  /// not that of [today].
  static String days(Plan plan, {required DateTime today}) {
    final Plan(:day, :lastDay) = plan;
    final year = day.year == today.year ? '' : '${day.year}년 ';
    return [
      '$year${DutyWords.dateWithWeekday(day)}',
      if (plan.nights > 0)
        lastDay.month == day.month
            ? '${lastDay.day}일 ${DutyWords.weekday(lastDay)}'
            : DutyWords.dateWithWeekday(lastDay),
    ].join(' – ');
  }

  /// `저녁 7시`, `저녁 7시 – 밤 9시`, `하루 종일`, `1박 2일`,
  /// `1박 2일 · 오전 9시부터`.
  static String hours(Plan plan) {
    final Plan(:start, :end, :nights) = plan;
    final from = start == null ? null : clock(start);
    final to = start == null || end == null ? null : clock(end);
    if (nights == 0) {
      return [from ?? '하루 종일', ?to].join(' – ');
    }
    final hours = from == null
        ? null
        : to == null
        ? '$from부터'
        : '$from – $to';
    return [length(nights), ?hours].join(' · ');
  }

  /// `12월 24일 저녁 7시`, `12월 24–26일`, for a message on it.
  static String when(Plan plan) => plan.nights > 0
      ? DutyWords.span(plan.day, plan.lastDay, withMonth: true)
      : [
          DutyWords.date(plan.day),
          if (plan.start case final start?) clock(start),
        ].join(' ');
}
