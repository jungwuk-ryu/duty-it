import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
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
  }

  @override
  void onClose() {
    _stored = null;
    super.onClose();
  }

  void updateFilter(VolunteerFilter filter) {
    final next = filter.normalized();
    _stored?.save(this.filter.toJson(), next.toJson());
    filterRx.value = next;
  }

  void resetFilter() {
    _stored?.reset();
    filterRx.value = const VolunteerFilter();
  }
}
