import 'package:duty_it/app/core/models/day_span.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:flutter/material.dart';

/// The events lists' conditions in words.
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
          label: _types(types),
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

  /// `세미나·웨비나`, `세미나 외 2개`.
  static String _types(List<String> codes) {
    final names = [
      for (final code in codes)
        compactEventTypeName(EventTypeCatalogService.nameFor(code)),
    ];
    return names.length <= 2
        ? names.join('·')
        : '${names.first} 외 ${names.length - 1}개';
  }
}
