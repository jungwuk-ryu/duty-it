import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';

/// How the days of the diary read in Korean.
abstract final class DiaryWords {
  /// `12월 17일 목 · 이브닝`, as it stands on a page. The year is only said
  /// where it is not the one of [now].
  static String title(
    DiaryDay at, {
    required DutyRoster roster,
    required DateTime now,
  }) => [
    [
      if (at.day.year != now.year) '${at.day.year}년',
      DutyWords.date(at.day),
      AppUtils.weekDay2Text(at.day.weekday),
    ].join(' '),
    ?dutyOn(at, roster: roster),
  ].join(' · ');

  /// The duty a nurse writes about, unless the roster has none for that day.
  static String? dutyOn(DiaryDay at, {required DutyRoster roster}) =>
      switch (at.role) {
        DiaryRole.nurse => roster.typeOn(at.day)?.name,
        DiaryRole.student => null,
      };

  /// `처음 쓴 시각 12월 18일 00:26`.
  static String since(DiaryPage page) => switch (page.writtenAt) {
    final time? => '처음 쓴 시각 ${DutyWords.date(time)} ${DutyWords.clockOf(time)}',
    null => '쓰기 시작한 시각이 남아요',
  };
}
