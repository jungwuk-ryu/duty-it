import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/models/stored_filter.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:get/get.dart';

class SearchFilterService extends GetxService {
  static final String storageBoxName = 'searchFilter';
  StoredFilter? _stored;

  final Rx<SearchFilter> filterRx = SearchFilter().obs;
  SearchFilter get filter => filterRx.value;

  /// In 1.6 someone could narrow the events tab to volunteering alone.
  /// There is no matching host filter on the new volunteer feed.
  bool get hadOnlyVolunteering =>
      _stored?.read((fields) {
        final names = fields['categories'];
        return !fields.containsKey('typeCodes') &&
            fields['host'] == null &&
            names is List &&
            names.length == 1 &&
            names.single == EventType.VOLUNTEER.displayName;
      }) ??
      false;

  EventTypeCatalogService? get _types =>
      Get.isRegistered<EventTypeCatalogService>()
      ? Get.find<EventTypeCatalogService>()
      : null;
  Worker? _typesWorker;

  @override
  void onInit() {
    super.onInit();
    _stored = StoredFilter(storageBoxName);
    final types = _types;
    if (types != null) {
      _typesWorker = ever(types.catalogRx, (_) => _followTypeList());
    }
    filterRx.value = _restore();
  }

  @override
  void onClose() {
    _typesWorker?.dispose();
    _stored = null;
    super.onClose();
  }

  /// A filter saved while volunteering was an event type picks it no more:
  /// volunteering has its own list and filter.
  static SearchFilter withoutVolunteering(SearchFilter filter) {
    final volunteering = EventType.VOLUNTEER.name;
    if (!filter.typeCodes.contains(volunteering)) return filter;
    return filter.copyWith(
      typeCodes: {
        for (final code in filter.typeCodes)
          if (code != volunteering) code,
      },
    );
  }

  void updateFilter(SearchFilter filter) {
    _stored?.save(this.filter.toJson(), filter.toJson());
    filterRx.value = _withListedTypes(filter);
  }

  SearchFilter _restore() => _withListedTypes(
    withoutVolunteering(_stored?.read(SearchFilter.fromJson) ?? filter),
  );

  /// A partial or older server list can hide a choice. Reapply it when
  /// the type returns, without changing the saved filter on refresh.
  void _followTypeList() {
    final next = _restore();
    if (next != filter) {
      filterRx.value = next;
    } else if (filter.typeCodes.isNotEmpty) {
      filterRx.refresh();
    }
  }

  /// [filter] without types missing from the server's list. The built-in
  /// list (before the first answer, or from a server without a list) never
  /// removes a choice.
  SearchFilter _withListedTypes(SearchFilter filter) {
    final catalog = _types?.catalog;
    if (catalog == null || !catalog.listed) return filter;
    final listed = filter.typeCodes.where(catalog.contains).toSet();
    return listed.length == filter.typeCodes.length
        ? filter
        : filter.copyWith(typeCodes: listed);
  }

  EventTypeCatalog get _catalog => _types?.catalog ?? EventTypeCatalog.builtIn;

  /// The query for the chosen types the app offers now.
  EventTypeQuery get typeQuery => _catalog.queryFor(filter.typeCodes);

  /// The events list's query: the chosen types, else every type, but never
  /// volunteering, which has a list of its own beside events. The server
  /// skips a code it no longer has.
  EventTypeQuery get feedTypeQuery {
    final catalog = _catalog;
    final offered = {for (final type in catalog.feedTypes) type.code};
    final chosen = filter.typeCodes.where(offered.contains);
    return catalog.queryFor(chosen.isEmpty ? offered : chosen);
  }

  bool hasFilterChanges() {
    return typeQuery.codes.isNotEmpty ||
        filter.host != null ||
        !filter.showEnded ||
        filter.eventDateFrom != null ||
        filter.eventDateTo != null ||
        filter.recruitment != RecruitmentFilter.all;
  }

  void resetFilter(bool softReset) {
    _stored?.reset();
    filterRx.value = const SearchFilter();
  }
}
