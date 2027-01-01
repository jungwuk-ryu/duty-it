import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/models/stored_filter.dart';
import 'package:get/get.dart';

class JobFilterService extends GetxService {
  static const String storageBoxName = 'jobFilter';
  StoredFilter? _stored;

  final Rx<JobFilter> filterRx = const JobFilter().obs;
  JobFilter get filter => filterRx.value;

  @override
  void onInit() {
    super.onInit();
    final stored = _stored = StoredFilter(storageBoxName);
    filterRx.value = _normalizeFilter(stored.read(JobFilter.fromJson));
  }

  @override
  void onClose() {
    _stored = null;
    super.onClose();
  }

  void updateFilter(JobFilter filter) {
    final next = _normalizeFilter(filter);
    _stored?.save(this.filter.toJson(), next.toJson());
    filterRx.value = next;
  }

  bool hasFilterChanges() {
    return filter.careerFilters.isNotEmpty ||
        filter.workRegions.isNotEmpty ||
        filter.employmentTypes.isNotEmpty ||
        filter.facilityTypes.isNotEmpty ||
        filter.shifts.isNotEmpty;
  }

  void resetFilter() {
    _stored?.reset();
    filterRx.value = const JobFilter();
  }

  JobFilter _normalizeFilter(JobFilter filter) {
    return filter.copyWith(
      careerFilters: {
        for (final career in filter.careerFilters)
          career == JobCareerFilter.noPreference
              ? JobCareerFilter.entry
              : career,
      },
      // Every shift is the same as any.
      shifts: filter.shifts.length == ShiftTime.values.length
          ? const {}
          : filter.shifts,
      workRegions: filter.workRegions
          .where(supportedJobFilterWorkRegions.contains)
          .toSet(),
      employmentTypes: filter.employmentTypes
          .where(supportedJobFilterEmploymentTypes.contains)
          .toSet(),
      // Closed postings no longer come, so leaving them out is no condition.
      showClosed: true,
    );
  }
}
