import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/live_count.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_counter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:get/get.dart';

/// The volunteer filter being edited, applied only on the apply button.
class VolunteerFilterViewController extends GetxController {
  /// [searchKeyword] stands in for the route's and [counter] for the page's
  /// own, for tests.
  VolunteerFilterViewController({
    String? searchKeyword,
    VolunteerFilterCounter? counter,
  }) : _givenKeyword = searchKeyword,
       _givenCounter = counter;

  final String? _givenKeyword;
  final VolunteerFilterCounter? _givenCounter;

  VolunteerFilterService get service => Get.find<VolunteerFilterService>();

  /// What the list is searched for, which the count goes by too.
  late final String? searchKeyword =
      _givenKeyword ??
      switch (Get.arguments) {
        final String keyword => keyword,
        _ => null,
      };

  /// The first of the days there are to pick from.
  final Rx<DateTime> _today = VolunteerListing.today.obs;
  DateTime get today => _today.value;

  final Rx<VolunteerFilter> _draft = const VolunteerFilter().obs;
  VolunteerFilter get draft => _draft.value;

  @override
  void onInit() {
    super.onInit();
    _draft.value = service.filter;
    ever(_draft, (_) => _recount());
    _recount();
  }

  @override
  void onClose() {
    _count.stop();
    super.onClose();
  }

  late final _counter =
      _givenCounter ?? VolunteerFilterCounter(keyword: searchKeyword);
  final _count = LiveCount<VolunteerFilterCount>();

  /// What the conditions leave in the list, or null while nobody can tell.
  VolunteerFilterCount? get count => _count.value;

  Future<void> _recount() async {
    // Without a condition there is more than anyone counts.
    if (!draft.hasChanges) {
      _count.clear();
      return;
    }
    await _count.restart(
      (_, isCurrent) => _counter.count(draft, isCurrent: isCurrent),
    );
  }

  /// Takes out the condition that leaves nothing to show.
  void lift(VolunteerFilterPart part) => _draft(part.liftedFrom(draft));

  void selectEligibility(VolunteerEligibility eligibility) =>
      _draft(draft.copyWith(eligibility: eligibility));

  void _selectFreeTime(VolunteerFreeTime freeTime) =>
      _draft(draft.copyWith(freeTime: freeTime));

  void toggleDay(DateTime day) {
    // The page may have been open since yesterday.
    _today.value = VolunteerListing.today;
    _selectFreeTime(draft.freeTime.toggling(day, today: today));
  }

  void toggleWeekday(Weekday weekday) {
    _today.value = VolunteerListing.today;
    _selectFreeTime(draft.freeTime.togglingWeekdays({weekday}, today: today));
  }

  void toggleTimeSlot(VolunteerTimeSlot slot) =>
      _selectFreeTime(draft.freeTime.togglingTime(slot));

  /// Empty for the whole country.
  void selectRegions(Set<WorkRegion> regions) =>
      _draft(draft.copyWith(regions: regions));

  void toggleCategory(VolunteerCategory category) =>
      _draft(draft.togglingCategory(category));

  void selectOnline(bool? online) =>
      _draft(draft.copyWith(online: () => online));

  set includeUpcoming(bool value) =>
      _draft(draft.copyWith(includeUpcoming: value));

  void reset() => _draft(const VolunteerFilter());

  void apply() {
    service.updateFilter(draft);
    AppUtils.back(result: true);
  }
}
