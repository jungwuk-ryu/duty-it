import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:flutter/material.dart';

/// The events lists' conditions in words.
abstract final class EventConditionWords {
  /// What the events lists are kept to now, but for whether an event is open
  /// for applications: a switch above them holds that.
  static List<FilterCondition<SearchFilter>> conditions(
    SearchFilterService service,
  ) {
    final filter = service.filter;
    final types = service.typeQuery.codes;
    final eventDates = _period(filter.eventDateFrom, filter.eventDateTo);
    final recruitmentDates = _period(
      filter.effectiveRecruitmentFrom,
      filter.effectiveRecruitmentTo,
    );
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
      if (eventDates != null)
        FilterCondition(
          name: '행사 기간',
          label: '행사 $eventDates',
          without: filter.copyWith(eventDateFrom: null, eventDateTo: null),
        ),
      if (recruitmentDates != null)
        FilterCondition(
          name: '모집 기간',
          label: '모집 $recruitmentDates',
          without: filter.copyWith(
            recruitment: RecruitmentFilter.all,
            recruitmentDateFrom: null,
            recruitmentDateTo: null,
          ),
        ),
      // None that are open for applications have ended.
      if (!filter.showEnded && !filter.onlyRecruiting)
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

  /// `2026.11.01`, `2026.11.01부터`, `2026.11.01–11.10`.
  static String? _period(DateTime? from, DateTime? to) {
    String date(DateTime value) =>
        AppUtils.formatIsoDate(value).replaceAll('-', '.');
    return switch ((from, to)) {
      (null, null) => null,
      (null, final to?) => '${date(to)}까지',
      (final from?, null) => '${date(from)}부터',
      (final from?, final to?) when AppUtils.isSameDay(from, to) => date(from),
      (final from?, final to?) when from.year == to.year =>
        '${date(from)}–${date(to).substring('2026.'.length)}',
      (final from?, final to?) => '${date(from)}–${date(to)}',
    };
  }
}
