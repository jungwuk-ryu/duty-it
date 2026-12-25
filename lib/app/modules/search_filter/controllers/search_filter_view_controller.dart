import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/modules/search_filter/widgets/host_selection_bottom_modal.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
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

  EventTypeCatalogService get _types =>
      EventTypeCatalogService.ensureRegistered();

  @override
  void onInit() {
    super.onInit();
    _filterRx.value = service.filter;
    // A list over five minutes old is read again while the screen is open.
    _types.refreshIfStale();
  }

  /// The event types to choose from: the server's list but volunteering,
  /// which has a list of its own. Read in an Obx, it follows the server's
  /// list.
  List<EventTypeInfo> get eventTypes => _types.catalog.feedTypes;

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
    AppUtils.back();
  }

  bool isTypeSelected(String code) => _filter.typeCodes.contains(code);

  void clearSelectedTypes() {
    _filterRx(_filter.copyWith(typeCodes: <String>{}));
  }

  void toggleType(String code) {
    final codes = Set<String>.from(_filter.typeCodes);
    if (!codes.remove(code)) codes.add(code);
    _filterRx(_filter.copyWith(typeCodes: codes));
  }

  /// Whether a type the app offers is chosen.
  bool hasSelectedTypes() => _filter.typeCodes.any(_types.catalog.contains);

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
