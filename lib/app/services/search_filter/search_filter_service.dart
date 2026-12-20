import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class SearchFilterService extends GetxService {
  static final String storageBoxName = 'searchFilter';

  final Rx<SearchFilter> filterRx = SearchFilter().obs;
  SearchFilter get filter => filterRx.value;

  EventTypeCatalogService? get _types =>
      Get.isRegistered<EventTypeCatalogService>()
      ? Get.find<EventTypeCatalogService>()
      : null;
  Worker? _typesWorker;

  @override
  void onInit() {
    super.onInit();
    final types = _types;
    if (types != null) {
      _typesWorker = ever(types.catalogRx, (_) => _followTypeList());
    }
    var box = GetStorage(storageBoxName);
    var json = box.read('filter');

    if (json != null) {
      try {
        if (json is Map) {
          filterRx.value = SearchFilter.fromJson(
            Map<String, dynamic>.from(json),
          );
        } else {
          box.remove('filter');
        }
      } catch (_) {
        box.remove('filter');
      }
    }

    filterRx.value = _withListedTypes(filter);

    debounce(filterRx, (_) {
      box.write('filter', filter.toJson());
    }, time: Duration(milliseconds: 300));
  }

  @override
  void onClose() {
    _typesWorker?.dispose();
    super.onClose();
  }

  void updateFilter(SearchFilter filter) {
    filterRx.value = _withListedTypes(filter);
  }

  /// The server's type list changed: the chosen types it no longer has are
  /// dropped, and chosen types make the lists read again, since what they
  /// cover may have changed with it.
  void _followTypeList() {
    final next = _withListedTypes(filter);
    if (next != filter) {
      filterRx.value = next;
    } else if (filter.typeCodes.isNotEmpty) {
      filterRx.refresh();
    }
  }

  /// [filter] without the types the server's list no longer has: an
  /// administrator removed them, and no event can have them. The built-in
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

  /// The query for the chosen types the app offers now.
  EventTypeQuery get typeQuery =>
      (_types?.catalog ?? EventTypeCatalog.builtIn).queryFor(filter.typeCodes);

  bool hasFilterChanges() {
    return typeQuery.codes.isNotEmpty ||
        filter.host != null ||
        !filter.showEnded ||
        filter.eventDateFrom != null ||
        filter.eventDateTo != null ||
        filter.recruitment != RecruitmentFilter.all;
  }

  void resetFilter(bool softReset) {
    var newFilter = SearchFilter();

    updateFilter(newFilter);
  }
}
