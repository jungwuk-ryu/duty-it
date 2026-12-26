import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:get/get.dart';

class JobFilterService extends GetxService {
  static const String storageBoxName = 'jobFilter';

  final Rx<JobFilter> filterRx = const JobFilter().obs;
  JobFilter get filter => filterRx.value;

  @override
  void onInit() {
    super.onInit();
    final box = LocalBox(storageBoxName);
    final json = box.read('filter');

    if (json != null) {
      try {
        if (json is Map) {
          filterRx.value = _normalizeFilter(
            JobFilter.fromJson(Map<String, dynamic>.from(json)),
          );
          box.write('filter', filter.toJson());
        } else {
          box.remove('filter');
        }
      } catch (_) {
        box.remove('filter');
      }
    }

    debounce(filterRx, (_) {
      box.write('filter', filter.toJson());
    }, time: const Duration(milliseconds: 300));
  }

  void updateFilter(JobFilter filter) {
    filterRx.value = _normalizeFilter(filter);
  }

  bool hasFilterChanges() {
    return filter.careerFilters.isNotEmpty ||
        filter.workRegions.isNotEmpty ||
        filter.employmentTypes.isNotEmpty ||
        filter.facilityTypes.isNotEmpty ||
        filter.shifts.isNotEmpty;
  }

  void resetFilter() {
    updateFilter(const JobFilter());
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
