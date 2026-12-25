import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:get/get.dart';

/// The volunteer filter being edited, applied only on the apply button.
class VolunteerFilterViewController extends GetxController {
  VolunteerFilterService get service => Get.find<VolunteerFilterService>();

  final Rx<VolunteerFilter> _draft = const VolunteerFilter().obs;
  VolunteerFilter get draft => _draft.value;

  /// The regions in the same order as the job filter's.
  List<WorkRegion> get regions => supportedJobFilterWorkRegions;

  @override
  void onInit() {
    super.onInit();
    _draft.value = service.filter;
  }

  void selectEligibility(VolunteerEligibility eligibility) =>
      _draft.value = draft.copyWith(eligibility: eligibility);

  /// The categories shown are selected, the default ones while none is
  /// picked.
  bool isCategoryShown(VolunteerCategory category) =>
      draft.effectiveCategories.contains(category);

  /// One category stays selected: the feed is always about something.
  void toggleCategory(VolunteerCategory category) {
    final next = Set<VolunteerCategory>.of(draft.effectiveCategories);
    if (!next.remove(category)) next.add(category);
    if (next.isEmpty) return;
    _draft.value = draft.copyWith(categories: next).normalized();
  }

  void toggleRegion(WorkRegion region) =>
      _draft.value = draft.copyWith(regions: _toggled(draft.regions, region));

  void clearRegions() => _draft.value = draft.copyWith(regions: const {});

  void toggleWeekday(Weekday day) => _draft.value = draft
      .copyWith(weekdays: _toggled(draft.weekdays, day))
      .normalized();

  void clearWeekdays() => _draft.value = draft.copyWith(weekdays: const {});

  void toggleTimeSlot(VolunteerTimeSlot slot) => _draft.value = draft
      .copyWith(timeSlots: _toggled(draft.timeSlots, slot))
      .normalized();

  void clearTimeSlots() => _draft.value = draft.copyWith(timeSlots: const {});

  void selectOnline(bool? online) =>
      _draft.value = draft.copyWith(online: () => online);

  set includeUpcoming(bool value) =>
      _draft.value = draft.copyWith(includeUpcoming: value);

  void reset() => _draft.value = const VolunteerFilter();

  void apply() {
    service.updateFilter(draft);
    AppUtils.back(result: true);
  }

  static Set<T> _toggled<T>(Set<T> values, T value) {
    final next = Set<T>.of(values);
    if (!next.remove(value)) next.add(value);
    return next;
  }
}
