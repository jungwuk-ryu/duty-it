import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_filter_controls.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Filters extends SearchFilterService {
  @override
  // In memory, without the kept filter.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late SearchFilterService service;
  setUp(() {
    Get.reset();
    Get.testMode = true;
    service = Get.put<SearchFilterService>(_Filters());
  });
  tearDown(Get.reset);

  testWidgets('removing a visible date condition preserves other filters', (
    tester,
  ) async {
    final eventFrom = DateTime(2099, 11, 1);
    service.updateFilter(
      SearchFilter(
        host: const Host(id: 7, name: '주최'),
        typeCodes: {'VOLUNTEER'},
        eventDateFrom: eventFrom,
        recruitment: RecruitmentFilter.withoutClosed,
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: EventFilterControls(
            sort: EventSortingType.latest,
            onSort: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('마감 제외'));
    await tester.pumpAndSettle();
    expect(service.filter.recruitment, RecruitmentFilter.all);
    expect(service.filter.eventDateFrom, eventFrom);
    expect(service.filter.host?.id, 7);
    expect(service.filter.typeCodes, {'VOLUNTEER'});
    await tester.tap(find.byTooltip('행사 기간 필터 해제'));
    await tester.pumpAndSettle();
    expect(service.filter.eventDateFrom, isNull);
    expect(find.text('주최'), findsOneWidget);

    // The switch and a period to apply in give way to each other.
    service.updateFilter(
      service.filter.copyWith(
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: eventFrom,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('모집 마감 2099년 11월 1일 이후'), findsOneWidget);
    await tester.tap(find.text('마감 제외'));
    await tester.pumpAndSettle();
    expect(find.text('모집 마감 2099년 11월 1일 이후'), findsNothing);
    expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
    expect(service.filter.recruitmentDateFrom, isNull);
    expect(service.filter.host?.id, 7);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
