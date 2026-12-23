import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_region_selection_bottom_modal.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How far the job list's nearby postings reach. The list hands it to its
/// own filter page and gets it back on apply; it is not part of the saved
/// filter, since widgets and alerts have no place to measure from.
class JobFilterDistance {
  const JobFilterDistance({required this.nearby, this.radiusKm});

  /// Whether the list is measured from the phone's place.
  final bool nearby;

  /// How far postings reach, or null for any distance.
  final int? radiusKm;
}

class JobFilterViewController extends GetxController {
  /// [arguments] stands in for the route's, for tests.
  JobFilterViewController({Object? arguments}) : _givenArguments = arguments;

  final Object? _givenArguments;

  JobFilterService get service => Get.find<JobFilterService>();

  final Rx<JobFilter> _filterRx = const JobFilter().obs;
  JobFilter get filter => _filterRx.value;

  JobFilterDistance? _distance;
  final RxnInt _radiusKm = RxnInt();

  @override
  void onInit() {
    super.onInit();
    final opened = _givenArguments ?? Get.arguments;
    _filterRx.value = opened is JobFilter ? opened : service.filter;
    if (opened is JobFilterDistance) {
      _distance = opened;
      _radiusKm.value = opened.nearby ? opened.radiusKm : null;
    }
  }

  /// Only the job list's own filter can limit the distance.
  bool get offersDistance => _distance != null;

  List<int> get nearbyRadii => JobViewController.nearbyRadii;

  /// How far postings will reach, or null for any distance.
  int? get radiusKm => _radiusKm.value;

  bool isRadiusSelected(int? km) => radiusKm == km;

  void selectRadius(int? km) => _radiusKm.value = km;

  /// A distance picked while nearby is off needs the phone's place. Reads
  /// the radius first, so an Obx built on it always has it to follow.
  bool get findsPlaceOnApply =>
      radiusKm != null && !(_distance?.nearby ?? true);

  List<JobCareerFilter> get careerFilters => supportedJobFilterCareers;

  List<JobEmploymentType> get employmentTypes =>
      supportedJobFilterEmploymentTypes;

  List<WorkRegion> get workRegions => supportedJobFilterWorkRegions;

  bool get showClosed => filter.showClosed;
  set showClosed(bool value) => _filterRx(filter.copyWith(showClosed: value));

  bool isCareerFilterSelected(JobCareerFilter? careerFilter) {
    if (careerFilter == null) {
      return filter.careerFilters.isEmpty;
    }
    return filter.careerFilters.contains(careerFilter);
  }

  void clearSelectedCareerFilters() {
    _filterRx(filter.copyWith(careerFilters: <JobCareerFilter>{}));
  }

  void toggleCareerFilterSelection(JobCareerFilter careerFilter) {
    final values = Set<JobCareerFilter>.from(filter.careerFilters);

    _filterRx(
      filter.copyWith(
        careerFilters: values.contains(careerFilter)
            ? (values..remove(careerFilter))
            : (values..add(careerFilter)),
      ),
    );
  }

  bool isEmploymentTypeSelected(JobEmploymentType? type) {
    if (type == null) {
      return filter.employmentTypes.isEmpty;
    }
    return filter.employmentTypes.contains(type);
  }

  void clearSelectedEmploymentTypes() {
    _filterRx(filter.copyWith(employmentTypes: <JobEmploymentType>{}));
  }

  void selectEmploymentType(JobEmploymentType? type) {
    _filterRx(
      filter.copyWith(
        employmentTypes: type == null ? <JobEmploymentType>{} : {type},
      ),
    );
  }

  List<FacilityType> get facilityTypes => FacilityType.values;

  bool isFacilityTypeSelected(FacilityType? type) => type == null
      ? filter.facilityTypes.isEmpty
      : filter.facilityTypes.contains(type);

  void clearSelectedFacilityTypes() {
    _filterRx(filter.copyWith(facilityTypes: <FacilityType>{}));
  }

  void toggleFacilityTypeSelection(FacilityType type) {
    final values = Set<FacilityType>.from(filter.facilityTypes);
    if (!values.remove(type)) values.add(type);
    _filterRx(filter.copyWith(facilityTypes: values));
  }

  bool isShiftSelected(ShiftTime? shift) =>
      shift == null ? filter.shifts.isEmpty : filter.shifts.contains(shift);

  void clearSelectedShifts() {
    _filterRx(filter.copyWith(shifts: <ShiftTime>{}));
  }

  void toggleShiftSelection(ShiftTime shift) {
    final values = Set<ShiftTime>.from(filter.shifts);
    if (!values.remove(shift)) values.add(shift);
    _filterRx(filter.copyWith(shifts: values));
  }

  bool isRegionSelected(WorkRegion? region) {
    if (region == null) {
      return filter.workRegions.isEmpty;
    }
    return filter.workRegions.contains(region);
  }

  void selectAllRegions() {
    _filterRx(filter.copyWith(workRegions: <WorkRegion>{}));
  }

  void toggleRegionSelection(WorkRegion region) {
    final values = Set<WorkRegion>.from(filter.workRegions);
    if (values.contains(region)) {
      values.remove(region);
    } else {
      values.add(region);
    }
    _filterRx(filter.copyWith(workRegions: values));
  }

  String get selectedRegionSummary {
    if (filter.workRegions.isEmpty) {
      return '전체';
    }

    final selected = workRegions
        .where(filter.workRegions.contains)
        .map((e) => e.displayName)
        .toList();
    if (selected.isEmpty) {
      return '전체';
    }

    if (selected.length == 1) {
      return selected.first;
    }

    return '${selected.first} 외 ${selected.length - 1}건';
  }

  bool get hasSelectedRegions => filter.workRegions.isNotEmpty;

  void onResetSettingsButtonClicked() {
    _filterRx(const JobFilter());
    _radiusKm.value = null;
  }

  void onApplyButtonClicked() {
    service.updateFilter(filter);
    final distance = _distance;
    Get.back(
      result: distance == null
          ? true
          : JobFilterDistance(
              nearby: distance.nearby || radiusKm != null,
              radiusKm: radiusKm,
            ),
    );
    HomeWidgetService.current?.onJobFilterApplied(filter);
  }

  void showRegionSelectionBottomModal() {
    showDuitBottomSheet(
      context: Get.context!,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const JobRegionSelectionBottomModal(),
    );
  }
}
