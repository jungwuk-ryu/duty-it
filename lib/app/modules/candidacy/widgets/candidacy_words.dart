import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';

/// How the days of an application read in Korean.
abstract final class CandidacyWords {
  /// `1월 14일 (목)`, `1월 14–15일`.
  static String days(SelectionDays days) => days.isOneDay
      ? DutyWords.dateWithWeekday(days.first)
      : DutyWords.span(days.first, days.last, withMonth: true);

  /// `1/14`, `1/14–15`, `1/30–2/2`.
  static String shortDays(SelectionDays days) {
    final first = DutyWords.shortDate(days.first);
    if (days.isOneDay) return first;
    final isOneMonth = days.first.month == days.last.month;
    return '$first–'
        '${isOneMonth ? days.last.day : DutyWords.shortDate(days.last)}';
  }

  /// Where the days of [step] come from. [posted] is what the posting says.
  static String sourceOf(
    Candidacy candidacy,
    SelectionStep step, {
    SelectionDays? posted,
  }) {
    final isOther = posted != null && posted != candidacy.schedule[step];
    return switch (candidacy.sourceOf(step)) {
      DaysSource.posting => '공고에서 읽었어요',
      DaysSource.own when isOther => '직접 넣었어요 · 공고에는 ${shortDays(posted)}',
      DaysSource.own => '직접 넣었어요',
      DaysSource.cleared when isOther => '비워 뒀어요 · 공고에는 ${shortDays(posted)}',
      DaysSource.cleared => '비워 뒀어요',
      DaysSource.open => '공고에서 아직 못 찾았어요',
    };
  }
}
