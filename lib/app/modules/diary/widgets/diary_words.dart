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

  /// What stands for a page where there is no room for all of it.
  static String gist(DiaryPage page) => switch (page) {
    DiaryPage(:final gist) when gist.isNotEmpty => gist,
    DiaryPage(mood: _?) => '기분만 남긴 날',
    DiaryPage(photo: _?) => '사진만 남긴 날',
    _ => '빈 장',
  };

  /// `11–12월 실습 일지`, for [pages] of a few months of one year. Of more there
  /// is nothing short to say.
  static String shelfOf(List<DiaryPage> pages) {
    const role = DiaryRole.student;
    if (pages.isEmpty) return role.title;
    final first = pages.last.day;
    final last = pages.first.day;
    if (first.year != last.year || last.month - first.month > 2) {
      return role.title;
    }
    final months = first.month == last.month
        ? '${last.month}월'
        : '${first.month}–${last.month}월';
    return '$months ${role.title}';
  }

  /// `처음 쓴 시각 12월 18일 00:26`.
  static String since(DiaryPage page) => switch (page.writtenAt) {
    final time? => '처음 쓴 시각 ${DutyWords.date(time)} ${DutyWords.clockOf(time)}',
    null => '쓰기 시작한 시각이 남아요',
  };
}
