import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:get/get.dart';

class HostSelectionController extends GetxController {
  static const int _pageSize = 500;
  static const int _maxPages = 20;

  final void Function(Host host)? onHostSelected;
  final SortDirection? sortDirection;
  final String? field;

  HostSelectionController({
    this.onHostSelected,
    this.sortDirection,
    this.field,
  });

  SearchFilterViewController get sfvController =>
      Get.find<SearchFilterViewController>();

  final List<Host> _hosts = <Host>[];
  final RxList<Host> filteredHosts = RxList<Host>();
  final RxBool isLoading = true.obs;
  final RxBool hasLoadError = false.obs;

  final RxString _query = RxString("");
  String get query => _query.value;
  set query(String v) => _query.value = v;

  @override
  void onInit() {
    super.onInit();
    debounce(_query, (_) {
      _searchHosts();
    }, time: Duration(milliseconds: 200));
  }

  @override
  void onReady() {
    super.onReady();
    fetchHosts();
  }

  Future<void> fetchHosts() async {
    isLoading.value = true;
    hasLoadError.value = false;
    final hosts = <Host>[];
    final ids = <int>{};
    // Read every page; a single large page silently dropped later hosts.
    for (var page = 0; page < _maxPages; page++) {
      final reqResult = await Get.find<ApiClient>().getHosts(
        page: page,
        size: _pageSize,
        sortDirection: sortDirection,
        field: field,
      );
      if (isClosed) return;
      if (reqResult is RequestFail) {
        if (hosts.isNotEmpty) break;
        hasLoadError.value = true;
        isLoading.value = false;
        return;
      }

      final pageHosts = (reqResult as RequestSuccess<List<Host>>).data;
      final added = pageHosts.where((host) => ids.add(host.id)).toList();
      hosts.addAll(added);
      if (added.isEmpty || pageHosts.length < _pageSize) break;
    }

    _hosts.assignAll(hosts);
    _searchHosts();
    isLoading.value = false;
  }

  void _searchHosts() {
    String query = _query.trim();

    if (query.isEmpty) {
      filteredHosts.assignAll(_hosts);
    } else {
      filteredHosts.assignAll(
        _hosts.where((e) => e.name.isCaseInsensitiveContains(query)),
      );
    }
  }

  void onHostSelect(Host host) {
    final callback = onHostSelected;
    if (callback != null) {
      callback(host);
    } else {
      sfvController.selectedHost = host;
    }
    AppUtils.back();
  }
}
