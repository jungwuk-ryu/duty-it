import 'package:duty_it/app/core/models/day_span.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:flutter/material.dart';

/// The events lists' conditions in words, which make a sentence on their
/// filter page: "1월에 열리는 세미나·웨비나 행사".
abstract final class EventConditionWords {
  /// What the events lists are kept to now, but for leaving out those that
  /// closed: a switch above them holds that.
  static List<FilterCondition<SearchFilter>> conditions(
    SearchFilterService service, {
    DateTime? today,
  }) {
    final filter = service.filter;
    final types = service.typeQuery.codes;
    today ??= kstToday();
    return [
      if (filter.host case final host?)
        FilterCondition(
          name: '주최',
          label: host.name,
          without: filter.copyWith(host: null),
          icon: Icons.business_outlined,
        ),
      if (types.isNotEmpty)
        FilterCondition(
          name: '카테고리',
          label: what(types),
          without: filter.copyWith(typeCodes: const {}),
        ),
      if (filter.eventPeriod.words(today: today) case final days?)
        FilterCondition(
          name: '행사 기간',
          label: '행사 $days',
          without: filter.copyWith(eventDateFrom: null, eventDateTo: null),
        ),
      if (filter.recruitmentPeriod.words(today: today) case final days?)
        FilterCondition(
          name: '모집 기간',
          // One end alone is about when they close, or when they open.
          label: switch (filter.recruitmentPeriod) {
            (from: _, to: null) => '모집 마감 $days',
            (from: null, to: _) => '모집 시작 $days',
            _ => '모집 $days',
          },
          without: filter.copyWith(
            recruitment: RecruitmentFilter.all,
            recruitmentDateFrom: null,
            recruitmentDateTo: null,
          ),
        ),
      // Without those that closed, none that ended are left.
      if (!filter.showEnded && !filter.withoutClosed)
        FilterCondition(
          name: '종료된 행사',
          label: '종료된 행사 안 보기',
          without: filter.copyWith(showEnded: true),
        ),
    ];
  }

  /// `세미나·웨비나`, `세미나 외 2가지`, `모든`.
  static String what(Iterable<String> codes) {
    final names = [
      for (final code in codes)
        compactEventTypeName(EventTypeCatalogService.nameFor(code)),
    ];
    return switch (names.length) {
      0 => '모든',
      1 || 2 => names.join('·'),
      _ => '${names.first} 외 ${names.length - 1}가지',
    };
  }

  /// `1월에 열리는`, `오늘 열리는`, `1월 10일 이후 열리는`. Null while any day
  /// will do.
  static String? held(DaySpan period, {required DateTime today}) =>
      switch (period.words(today: today)) {
        final days? => '${_during(period, days)} 열리는',
        null => null,
      };

  /// `1월에 모집하는`, `1월 10일 이후 마감하는`. Null while any day will do.
  static String? recruiting(DaySpan period, {required DateTime today}) {
    final days = period.words(today: today);
    return switch (period) {
      _ when days == null => null,
      // One end alone is about when they close, or when they open.
      (from: _, to: null) => '$days 마감하는',
      (from: null, to: _) => '$days 모집을 시작하는',
      _ => '${_during(period, days)} 모집하는',
    };
  }

  /// [days] with the particle it takes, if any: `1월에`, `오늘`, `1월 이후`.
  static String _during(DaySpan period, String days) {
    final isOpen = period.from == null || period.to == null;
    return isOpen || days == '오늘' || days == '내일' ? days : '$days에';
  }

  /// What there is of a type. For one that came after this version, the
  /// server's own words.
  static String? examplesOf(EventTypeInfo type) => switch (type.code) {
    'CONFERENCE' => '학회·협회의 심포지엄, 포럼',
    'SEMINAR' => '특강, 설명회, 집담회',
    'WEBINAR' => '온라인으로 듣는 강연',
    'WORKSHOP' => '직접 해 보는 실습, 토의',
    'CONTEST' => '논문, 사진, 아이디어 공모',
    'CONTINUING_EDUCATION' => '면허 신고에 필요한 교육',
    'EDUCATION' => '연수강좌, 술기·자격 과정',
    'TRAINING' => '해외 연수, 기관 방문',
    'SUPPORTERS' => '기자단, 홍보대사 활동',
    'INTERNSHIP' => '정신건강간호사 수련, 인턴십',
    'ETC' => '댓글 이벤트, 챌린지',
    _ => type.description?.split('. ').first.replaceFirst(RegExp(r'\.$'), ''),
  };
}
