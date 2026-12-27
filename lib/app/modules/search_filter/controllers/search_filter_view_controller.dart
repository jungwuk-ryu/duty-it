import 'package:duty_it/app/core/models/day_span.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/live_count.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/event_filter_counter.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:get/get.dart';

/// The events filter being edited, applied only on the apply button.
class SearchFilterViewController extends GetxController {
  /// [list] stands in for the route's, for tests.
  SearchFilterViewController({EventListScope? list, DateTime Function()? now})
    : _givenList = list,
      _now = now ?? DateTime.now;

  final EventListScope? _givenList;
  final DateTime Function() _now;

  /// The list the page opens from.
  late final EventListScope _list;
  bool get isBookmarks => _list.isBookmarks;

  SearchFilterService get service => Get.find<SearchFilterService>();
  EventTypeCatalogService get _types =>
      EventTypeCatalogService.ensureRegistered();

  /// How many months there are to fill in: a season ahead and the next.
  static const _monthsAhead = 6;

  /// The day the months are counted from.
  late final Rx<DateTime> _today = kstToday(now: _now()).obs;
  DateTime get today => _today.value;
  List<DateTime> get months => DaySpanMonths.ahead(today, _monthsAhead);

  /// Also holds what does not count yet, such as a period without a day.
  final Rx<SearchFilter> _draft = const SearchFilter().obs;
  SearchFilter get draft => _draft.value;

  /// What the list will be kept to.
  SearchFilter get filter => _offered.settled;

  /// The draft with the types there are to pick from now.
  SearchFilter get _offered => draft.copyWith(typeCodes: pickedTypes);

  bool get canReset => _offered != const SearchFilter();
  bool get isAnySet => filter != const SearchFilter();

  Worker? _typesWorker;

  @override
  void onInit() {
    super.onInit();
    final list = _givenList ?? Get.arguments;
    _list = list is EventListScope ? list : const EventListScope();
    _counter = EventFilterCounter(_list);
    _draft.value = service.filter;
    ever(_draft, (_) => _recount());
    _typesWorker = ever(_types.catalogRx, (_) => _recount());
    _recount();
    // A list over five minutes old is read again while the screen is open.
    _types.refreshIfStale();
  }

  @override
  void onClose() {
    _typesWorker?.dispose();
    _count.stop();
    super.onClose();
  }

  late final EventFilterCounter _counter;
  final _count = LiveCount<EventFilterCount>();

  /// What the conditions leave in the list, or null while nobody can tell.
  EventFilterCount? get count => _count.value;

  Future<void> _recount() async {
    // Without a condition there is more than anyone counts.
    if (!isAnySet) {
      _count.clear();
      return;
    }
    await _count.restart(
      (_, isCurrent) => _counter.count(filter, isCurrent: isCurrent),
    );
  }

  /// Takes out the condition that leaves nothing to show.
  void lift(EventFilterPart part) => _draft(part.liftedFrom(draft));

  void _selectEventPeriod(DaySpan period) => _draft(
    draft.copyWith(eventDateFrom: period.from, eventDateTo: period.to),
  );

  void toggleMonth(DateTime month) {
    // The page may have been open since last month.
    _today.value = kstToday(now: _now());
    if (!months.contains(month)) return;
    _selectEventPeriod(draft.eventPeriod.togglingMonth(month, months));
  }

  set eventDateFrom(DateTime? day) =>
      _selectEventPeriod((from: day, to: draft.eventDateTo));
  set eventDateTo(DateTime? day) =>
      _selectEventPeriod((from: draft.eventDateFrom, to: day));

  /// The event types to choose from: the server's list but volunteering,
  /// which has a list of its own. Read in an Obx, it follows the server's
  /// list.
  List<EventTypeInfo> get eventTypes => _types.catalog.feedTypes;

  Set<String> get pickedTypes => {
    for (final type in eventTypes)
      if (draft.typeCodes.contains(type.code)) type.code,
  };

  void toggleType(String code) {
    final codes = draft.typeCodes;
    _draft(
      draft.copyWith(
        typeCodes: codes.contains(code)
            ? codes.difference({code})
            : {...codes, code},
      ),
    );
  }

  void selectRecruitment(RecruitmentFilter recruitment) =>
      _draft(draft.copyWith(recruitment: recruitment));

  set recruitmentDateFrom(DateTime? day) =>
      _draft(draft.copyWith(recruitmentDateFrom: day));
  set recruitmentDateTo(DateTime? day) =>
      _draft(draft.copyWith(recruitmentDateTo: day));

  /// Null for any host.
  void selectHost(Host? host) => _draft(draft.copyWith(host: host));

  /// Those that ended have closed as well, so showing them takes the ones that
  /// closed back in.
  set showEnded(bool value) => _draft(
    draft.copyWith(
      showEnded: value,
      recruitment: value && draft.withoutClosed
          ? RecruitmentFilter.all
          : draft.recruitment,
    ),
  );

  void reset() => _draft(const SearchFilter());

  void apply() {
    // Also the types there are not to pick from now, which can come back.
    service.updateFilter(draft.settled);
    AppUtils.back(result: true);
  }
}
