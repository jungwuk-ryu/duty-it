import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/modules/search_filter/widgets/host_selection_bottom_modal.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';

import 'package:get/get.dart';

class SearchFilterViewController extends GetxController {
  SearchFilterService get service => Get.find<SearchFilterService>();

  final Rx<SearchFilter> _filterRx = SearchFilter().obs;
  SearchFilter get _filter => _filterRx.value;

  Host? get selectedHost => _filter.host;
  set selectedHost(Host? v) => _filterRx(_filter.copyWith(host: v));

  bool get showEnded => _filter.showEnded;
  set showEnded(bool v) => _filterRx(_filter.copyWith(showEnded: v));

  RecruitmentFilter get recruitment => _filter.recruitment;
  set recruitment(RecruitmentFilter value) =>
      _filterRx(_filter.copyWith(recruitment: value));

  DateTime? get eventDateFrom => _filter.eventDateFrom;
  set eventDateFrom(DateTime? value) =>
      _filterRx(_filter.copyWith(eventDateFrom: value));
  DateTime? get eventDateTo => _filter.eventDateTo;
  set eventDateTo(DateTime? value) =>
      _filterRx(_filter.copyWith(eventDateTo: value));
  DateTime? get recruitmentDateFrom => _filter.recruitmentDateFrom;
  set recruitmentDateFrom(DateTime? value) =>
      _filterRx(_filter.copyWith(recruitmentDateFrom: value));
  DateTime? get recruitmentDateTo => _filter.recruitmentDateTo;
  set recruitmentDateTo(DateTime? value) =>
      _filterRx(_filter.copyWith(recruitmentDateTo: value));

  bool _ordered(DateTime? from, DateTime? to) =>
      from == null ||
      to == null ||
      !AppUtils.calendarDay(from).isAfter(AppUtils.calendarDay(to));

  bool get canApply =>
      _ordered(eventDateFrom, eventDateTo) &&
      (recruitment != RecruitmentFilter.dateRange ||
          ((recruitmentDateFrom != null || recruitmentDateTo != null) &&
              _ordered(recruitmentDateFrom, recruitmentDateTo)));

  @override
  void onInit() {
    super.onInit();
    _filterRx.value = service.filter;
  }

  List<String> getCategories() {
    return EventType.feedTypes.map((e) => e.displayName).toList();
  }

  void onResetSettingsButtonClicked() {
    _filterRx(SearchFilter());
  }

  void onApplyButtonClicked() {
    if (!canApply) return;
    service.updateFilter(
      _filter.copyWith(
        recruitmentDateFrom: _filter.effectiveRecruitmentFrom,
        recruitmentDateTo: _filter.effectiveRecruitmentTo,
      ),
    );
    Get.back();
  }

  bool isCategorySelected(String category) {
    return _filter.categories.contains(category);
  }

  void clearSelectedCategories() {
    _filterRx(_filter.copyWith(categories: <String>{}));
  }

  void toggleCategorySelection(String category) {
    var set = Set<String>.from(_filter.categories);

    _filterRx(
      _filter.copyWith(
        categories: set.contains(category)
            ? (set..remove(category))
            : (set..add(category)),
      ),
    );
  }

  bool hasSelectedCategories() {
    return _filter.categories.isNotEmpty;
  }

  void showHostSelectionBottomModal() {
    showDuitBottomSheet(
      context: Get.context!,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => HostSelectionBottomModal(),
    );
  }

  void clearSelectedHost() {
    selectedHost = null;
  }
}
