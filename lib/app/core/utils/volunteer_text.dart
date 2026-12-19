import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';

/// How a volunteer program reads on its card and page.
abstract final class VolunteerText {
  /// Where applications stand: `D-3`, `오늘 마감`, `1월 6일 모집 시작`, `마감`.
  static String status(VolunteerProgram program, {DateTime? now}) =>
      recruitment(
        program.status,
        start: program.recruitStartDate,
        end: program.recruitEndDate,
        now: now,
      );

  static String recruitment(
    VolunteerStatus status, {
    DateTime? start,
    DateTime? end,
    DateTime? now,
  }) {
    switch (status) {
      case VolunteerStatus.open:
        if (end == null) return '모집 중';
        final days = kstDaysUntil(end, now: now);
        if (days < 0) return '마감';
        return days == 0 ? '오늘 마감' : 'D-$days';
      case VolunteerStatus.upcoming:
        if (start == null) return '모집 예정';
        return '${date(start, now: now)} 모집 시작';
      case VolunteerStatus.closed:
        return '마감';
      case VolunteerStatus.unknown:
        return '';
    }
  }

  /// Where applications stand, as a program's page says it at the top:
  /// `모집 중 · D-3`, `모집 예정`, `모집 마감`.
  static String pageStatus(VolunteerProgram program, {DateTime? now}) {
    switch (program.status) {
      case VolunteerStatus.open:
        final end = program.recruitEndDate;
        if (end == null) return '모집 중';
        final days = kstDaysUntil(end, now: now);
        if (days < 0) return '모집 마감';
        return days == 0 ? '모집 중 · 오늘 마감' : '모집 중 · D-$days';
      case VolunteerStatus.upcoming:
        return '모집 예정';
      case VolunteerStatus.closed:
        return '모집 마감';
      case VolunteerStatus.unknown:
        return '';
    }
  }

  /// A deadline that counts down, drawn in the accent color.
  static bool isCountingDown(String status) =>
      status.startsWith('D-') || status == '오늘 마감';

  /// `서울 종로구`, or the place itself when the region is unknown.
  static String? location(VolunteerProgram program) {
    if (program.isOnline) return VolunteerTag.online.displayName;
    return area(program.region, program.sigungu) ?? program.place;
  }

  /// `서울 종로구`, `서울`, or null when neither is known.
  static String? area(WorkRegion? region, String? sigungu) {
    final parts = [
      if (region != null && region != WorkRegion.etc) region.displayName,
      ?sigungu,
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// `월·수 오전`, `평일 저녁`, `주말`.
  static String? schedule(
    List<Weekday> weekdays,
    List<VolunteerTimeSlot> timeSlots,
  ) {
    final days = VolunteerText.days(weekdays);
    final slots = timeSlots.length == VolunteerTimeSlot.values.length
        ? null
        : timeSlots.map((slot) => slot.displayName).join('·');
    final parts = [?days, if (slots != null && slots.isNotEmpty) slots];
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// `월·수`, `평일`, `주말`, `매일`.
  static String? days(Iterable<Weekday> weekdays) {
    final days = weekdays.toSet();
    if (days.isEmpty) return null;
    if (days.length == Weekday.values.length) return '매일';
    final weekend = {Weekday.saturday, Weekday.sunday};
    final weekdaysOnly = Weekday.values.where((day) => !day.isWeekend);
    if (days.length == 5 && days.containsAll(weekdaysOnly)) return '평일';
    if (days.length == 2 && days.containsAll(weekend)) return '주말';
    return [
      for (final day in Weekday.values)
        if (days.contains(day)) day.shortName,
    ].join('·');
  }

  /// `12월 11일`, or `2027년 1월 6일` outside this year.
  static String date(DateTime day, {DateTime? now}) {
    final thisYear = _today(now).year;
    final text = '${day.month}월 ${day.day}일';
    return day.year == thisYear ? text : '${day.year}년 $text';
  }

  /// `12월 11일 (목)`.
  static String dateWithWeekday(DateTime day, {DateTime? now}) =>
      '${date(day, now: now)} (${AppUtils.weekDay2Text(day.weekday)})';

  /// `12월 11일 ~ 12월 20일`, a single day as itself.
  static String? period(DateTime? start, DateTime? end, {DateTime? now}) {
    if (start == null && end == null) return null;
    if (start == null) return '${date(end!, now: now)}까지';
    if (end == null || end == start) return date(start, now: now);
    final endText = end.year == start.year
        ? '${end.month}월 ${end.day}일'
        : date(end, now: now);
    return '${date(start, now: now)} ~ $endText';
  }

  /// `10명 모집`, `10명 모집에 3명 신청`. It reads right when more apply
  /// than are taken too: `3명 모집에 5명 신청`.
  static String? headcount(int? recruitCount, int? appliedCount) {
    if (recruitCount == null || recruitCount <= 0) return null;
    if (appliedCount == null || appliedCount <= 0) return '$recruitCount명 모집';
    return '$recruitCount명 모집에 $appliedCount명 신청';
  }

  /// What the card lists under its title.
  static List<String> facts(VolunteerProgram program, {DateTime? now}) => [
    ?location(program),
    ?period(program.activityStartDate, program.activityEndDate, now: now),
    ?schedule(program.weekdays, program.timeSlots),
    ?headcount(program.recruitCount, program.appliedCount),
  ];

  /// The card's chips: what it is about, who may join, and the portals that
  /// record its hours.
  static List<String> chips(VolunteerProgram program) => [
    // `기타` says nothing about the program, so a card leaves it out.
    if (program.category != VolunteerCategory.other)
      program.category.displayName,
    for (final tag in program.tags)
      if (tag != VolunteerTag.online) tag.displayName,
    for (final source in program.sources)
      if (source.recordsHours) source.shortName,
    if (program.openSessionCount > 1) '회차 ${program.openSessionCount}개',
  ];

  /// Who of nursing students and nurses may join: `간호학생·간호사`, or
  /// null when it is neither.
  static String? eligibility(List<VolunteerEligibility> eligibleFor) {
    final names = [
      for (final eligibility in VolunteerEligibility.values)
        if (eligibility != VolunteerEligibility.all &&
            eligibleFor.contains(eligibility))
          eligibility.displayName,
    ];
    return names.isEmpty ? null : names.join('·');
  }

  /// `18세 이상`, `65세 이하`, `18~65세`.
  static String? age(int? minAge, int? maxAge) {
    final min = minAge != null && minAge > 0 ? minAge : null;
    final max = maxAge != null && maxAge > 0 && maxAge < 100 ? maxAge : null;
    if (min != null && max != null) {
      return min == max ? '$min세' : '$min~$max세';
    }
    if (min != null) return '$min세 이상';
    if (max != null) return '$max세 이하';
    return null;
  }

  /// `09:00 ~ 12:00`, or the one end that is known.
  static String? timeRange(String? start, String? end) {
    if (start == null && end == null) return null;
    if (start == null) return '$end까지';
    if (end == null || end == start) return '$start부터';
    return '$start ~ $end';
  }

  /// The portals it was posted on, by their full names.
  static String sources(List<VolunteerSource> sources) =>
      sources.map((source) => source.displayName).join(', ');

  static DateTime _today(DateTime? now) =>
      (now ?? DateTime.now()).toUtc().seoulWallTime;
}
