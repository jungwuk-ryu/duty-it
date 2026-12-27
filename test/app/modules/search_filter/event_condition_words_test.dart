import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Filters extends SearchFilterService {
  @override
  // In memory, without the kept filter.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  final service = _Filters();
  final today = DateTime.utc(2026, 10, 20);
  final from = DateTime(2026, 11);
  final to = DateTime(2026, 11, 10);

  List<String> labelsOf(SearchFilter filter) {
    service.updateFilter(filter);
    return [
      for (final condition in EventConditionWords.conditions(
        service,
        today: today,
      ))
        condition.label,
    ];
  }

  test('say what the switch above the list does not', () {
    for (final (filter, labels) in [
      (const SearchFilter(), const <String>[]),
      (const SearchFilter(host: Host(id: 7, name: '별빛학회')), ['별빛학회']),
      (const SearchFilter(typeCodes: {'CONFERENCE', 'SEMINAR'}), ['학술대회·세미나']),
      (
        const SearchFilter(typeCodes: {'SEMINAR', 'WEBINAR', 'EDUCATION'}),
        ['세미나 외 2개'],
      ),
      (const SearchFilter(showEnded: false), ['종료된 행사 안 보기']),
      (SearchFilter(eventDateFrom: from), ['행사 11월 1일 이후']),
      (SearchFilter(eventDateTo: to), ['행사 11월 10일까지']),
      (SearchFilter(eventDateFrom: to, eventDateTo: to), ['행사 11월 10일']),
      (
        SearchFilter(eventDateFrom: from, eventDateTo: to),
        ['행사 11월 1일~10일'],
      ),
      (
        SearchFilter(eventDateFrom: from, eventDateTo: DateTime(2027, 1, 31)),
        ['행사 11월~1월'],
      ),
      (
        SearchFilter(
          recruitment: RecruitmentFilter.dateRange,
          recruitmentDateFrom: from,
          recruitmentDateTo: to,
        ),
        ['모집 11월 1일~10일'],
      ),
      // The one end is the last day to close on, not to open on.
      (
        SearchFilter(
          recruitment: RecruitmentFilter.dateRange,
          recruitmentDateFrom: from,
        ),
        ['모집 마감 11월 1일 이후'],
      ),
      (
        SearchFilter(
          recruitment: RecruitmentFilter.dateRange,
          recruitmentDateTo: to,
        ),
        ['모집 시작 11월 10일까지'],
      ),
      // Then none that ended are left to leave out, nor is a period asked for.
      (
        SearchFilter(
          recruitment: RecruitmentFilter.withoutClosed,
          recruitmentDateFrom: from,
          showEnded: false,
        ),
        const <String>[],
      ),
    ]) {
      expect(labelsOf(filter), labels, reason: '${filter.toJson()}');
    }
  });

  test('are let go of one by one', () {
    final labels = labelsOf(
      SearchFilter(
        host: const Host(id: 7, name: '별빛학회'),
        typeCodes: const {'SEMINAR'},
        eventDateFrom: from,
        eventDateTo: to,
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: from,
        recruitmentDateTo: to,
        showEnded: false,
      ),
    );
    expect(labels, hasLength(5));
    for (final condition in EventConditionWords.conditions(
      service,
      today: today,
    )) {
      expect(labelsOf(condition.without), [
        for (final label in labels)
          if (label != condition.label) label,
      ]);
    }
  });
}
