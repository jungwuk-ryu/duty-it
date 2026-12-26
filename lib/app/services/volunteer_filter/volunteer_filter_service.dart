import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:get/get.dart';

/// Keeps the volunteer feed's filter across launches.
class VolunteerFilterService extends GetxService {
  static const String storageBoxName = 'volunteerFilter';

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
    final box = LocalBox(storageBoxName);
    final json = box.read('filter');
    if (json is Map) {
      try {
        filterRx.value = VolunteerFilter.fromJson(
          Map<String, dynamic>.from(json),
        );
      } catch (_) {
        box.remove('filter');
      }
    } else if (json != null) {
      box.remove('filter');
    }

    debounce(filterRx, (_) {
      box.write('filter', filter.toJson());
    }, time: const Duration(milliseconds: 300));
  }

  void updateFilter(VolunteerFilter filter) {
    filterRx.value = filter.normalized();
  }

  void resetFilter() => updateFilter(const VolunteerFilter());
}
