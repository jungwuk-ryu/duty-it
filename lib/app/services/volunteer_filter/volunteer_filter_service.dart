import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/services/models/stored_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:get/get.dart';

/// Keeps the volunteer feed's filter across launches.
class VolunteerFilterService extends GetxService {
  static const String storageBoxName = 'volunteerFilter';
  StoredFilter? _stored;

  final Rx<VolunteerFilter> filterRx = const VolunteerFilter().obs;
  VolunteerFilter get filter => filterRx.value;

  bool get hasFilterChanges => filter.hasChanges;

  /// Who the person filters the feed for, as a first guess at who they are.
  static VolunteerEligibility get chosenEligibility =>
      Get.isRegistered<VolunteerFilterService>()
      ? Get.find<VolunteerFilterService>().filter.eligibility
      : VolunteerEligibility.all;

  @override
  void onInit() {
    super.onInit();
    final stored = _stored = StoredFilter(storageBoxName);
    filterRx.value = stored.read(VolunteerFilter.fromJson);
    // On disk too, where they would outweigh the days of the week picked next.
    dropPassedDays();
  }

  @override
  void onClose() {
    _stored = null;
    super.onClose();
  }

  /// Days that are over do not come in: a page left open overnight may still
  /// have them.
  void updateFilter(VolunteerFilter filter) {
    final next = filter
        .copyWith(freeTime: filter.freeTime.since(VolunteerListing.today))
        .normalized();
    _stored?.save(this.filter.toJson(), next.toJson());
    filterRx.value = next;
  }

  /// Takes out the days that are over, if any are.
  bool dropPassedDays() {
    final freeTime = filter.freeTime.since(VolunteerListing.today);
    if (freeTime == filter.freeTime) return false;
    updateFilter(filter.copyWith(freeTime: freeTime));
    return true;
  }

  void resetFilter() {
    _stored?.reset();
    filterRx.value = const VolunteerFilter();
  }
}
