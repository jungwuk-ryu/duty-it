import 'dart:async';

import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_counter.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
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

/// The list the filter page opens from, and what else narrows it.
class JobFilterScope {
  const JobFilterScope({
    this.opened,
    this.distance,
    this.origin,
    this.searchKeyword,
    this.isBookmarks = false,
  });

  /// What a home-screen widget opened the list with, in place of the
  /// person's own filter.
  final JobFilter? opened;

  /// Null for a list that has no place to measure from.
  final JobFilterDistance? distance;

  /// Where nearby postings are measured from, once it is known.
  final NearbyOrigin? origin;
  final String? searchKeyword;
  final bool isBookmarks;
}

class JobFilterViewController extends GetxController {
  /// [arguments] stand in for the route's and [counter] for the page's own,
  /// for tests.
  JobFilterViewController({Object? arguments, JobFilterCounter? counter})
    : _givenArguments = arguments,
      _givenCounter = counter;

  final Object? _givenArguments;
  final JobFilterCounter? _givenCounter;

  JobFilterService get service => Get.find<JobFilterService>();

  JobFilterScope _scope = const JobFilterScope();

  final Rx<JobFilter> _filterRx = const JobFilter().obs;
  JobFilter get filter => _filterRx.value;

  final RxnInt _radiusKm = RxnInt();
  Worker? _nearbySubscription;

  @override
  void onInit() {
    super.onInit();
    if (_givenArguments ?? Get.arguments case final JobFilterScope scope) {
      _scope = scope;
    }
    _filterRx.value = _scope.opened ?? service.filter;
    if (_scope.distance case JobFilterDistance(nearby: true, :final radiusKm)) {
      _radiusKm.value = radiusKm;
    }
    if (_scope.origin != null && Get.isRegistered<JobViewController>()) {
      _nearbySubscription = Get.find<JobViewController>().onNearbyDisabled(
        _clearOrigin,
      );
    }
    everAll([_filterRx, _radiusKm], (_) => _recount());
    _recount();
  }

  @override
  void onClose() {
    _nearbySubscription?.dispose();
    _outdated?.cancel();
    super.onClose();
  }

  /// Whether any condition is left to lift.
  bool get isAnySet =>
      radiusKm != null ||
      filter.copyWith(showClosed: true) != const JobFilter();

  /// Whether the list holds every posting until a condition is set.
  bool get opensFromEverything =>
      _scope.searchKeyword == null &&
      _scope.origin == null &&
      !_scope.isBookmarks;

  late JobFilterCounter _counter = _newCounter();

  JobFilterCounter _newCounter() =>
      _givenCounter ??
      JobFilterCounter(
        searchKeyword: _scope.searchKeyword,
        isBookmarks: _scope.isBookmarks,
        origin: _scope.origin,
      );

  void _clearOrigin() {
    if (isClosed || _scope.origin == null) return;
    _scope = JobFilterScope(
      opened: _scope.opened,
      distance: const JobFilterDistance(nearby: false),
      searchKeyword: _scope.searchKeyword,
      isBookmarks: _scope.isBookmarks,
    );
    // Counts and the counter's cached pages belong to the old location.
    _counter = _newCounter();
    _count.value = null;
    if (radiusKm != null) {
      _radiusKm.value = null;
    } else {
      _recount();
    }
  }

  final Rxn<JobFilterCount> _count = Rxn();
  int _countRevision = 0;

  /// Most numbers change at once. One that takes longer to count leaves the
  /// last, which is about other conditions, in sight for no longer than this.
  static const _changeover = Duration(milliseconds: 100);
  Timer? _outdated;

  /// What the conditions leave in the list, or null while nobody can tell.
  JobFilterCount? get count => _count.value;

  Future<void> _recount() async {
    final revision = ++_countRevision;
    _outdated?.cancel();
    // Every posting is more than anyone counts, and what is around a place
    // is not known before the place is.
    if (!isAnySet || (radiusKm != null && _scope.origin == null)) {
      _count.value = null;
      return;
    }
    bool isCurrent() => !isClosed && revision == _countRevision;
    void show(JobFilterCount? count) {
      if (!isCurrent()) return;
      _outdated?.cancel();
      _count.value = count;
    }

    _outdated = Timer(_changeover, () => show(null));
    show(
      await _counter.count(
        filter,
        radiusKm: radiusKm,
        onWait: show,
        isCurrent: isCurrent,
      ),
    );
  }

  /// Takes out the condition that leaves nothing to show.
  void lift(JobFilterPart part) => _filterRx(part.liftedFrom(filter));

  /// Only the job list's own filter can limit the distance.
  bool get offersDistance => _scope.distance != null;

  List<int> get nearbyRadii => JobViewController.nearbyRadii;

  /// How far postings will reach, or null for any distance.
  int? get radiusKm => _radiusKm.value;

  void selectRadius(int? km) => _radiusKm.value = km;

  /// Whether the list will be measured from the phone's place.
  bool get isNearby => radiusKm != null || (_scope.distance?.nearby ?? false);

  /// A distance picked while nearby is off needs the phone's place. Reads
  /// the radius first, so an Obx built on it always has it to follow.
  bool get findsPlaceOnApply =>
      radiusKm != null && !(_scope.distance?.nearby ?? true);

  void toggleCareer(JobCareerFilter career) => _filterRx(
    filter.copyWith(careerFilters: _toggling(filter.careerFilters, career)),
  );

  /// Null for any contract.
  void selectEmploymentType(JobEmploymentType? type) => _filterRx(
    filter.copyWith(employmentTypes: type == null ? const {} : {type}),
  );

  void toggleFacilityType(FacilityType type) => _filterRx(
    filter.copyWith(facilityTypes: _toggling(filter.facilityTypes, type)),
  );

  void toggleShift(ShiftTime shift) => _filterRx(filter.togglingShift(shift));

  /// Empty for the whole country.
  void selectRegions(Set<WorkRegion> regions) =>
      _filterRx(filter.copyWith(workRegions: regions));

  static Set<T> _toggling<T>(Set<T> values, T value) =>
      values.contains(value) ? values.difference({value}) : {...values, value};

  void reset() {
    _filterRx(const JobFilter());
    _radiusKm.value = null;
  }

  void apply() {
    service.updateFilter(filter);
    final distance = _scope.distance;
    AppUtils.back(
      result: distance == null
          ? true
          : JobFilterDistance(nearby: isNearby, radiusKm: radiusKm),
    );
    HomeWidgetService.current?.onJobFilterApplied(filter);
  }
}
