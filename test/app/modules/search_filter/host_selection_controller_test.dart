import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/search_filter/controllers/host_selection_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api(int count)
    : hosts = [for (var id = 1; id <= count; id++) Host(id: id, name: '$id')];

  final List<Host> hosts;
  final pages = <int>[];

  @override
  void onInit() {}

  @override
  Future<RequestResult<List<Host>>> getHosts({
    int page = 0,
    int size = 10,
    SortDirection? sortDirection,
    String? field,
  }) async {
    pages.add(page);
    return RequestSuccess(hosts.skip(page * size).take(size).toList());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test('hosts beyond the first page are listed', () async {
    final api = Get.put<ApiClient>(_Api(503)) as _Api;
    final controller = Get.put(HostSelectionController(onHostSelected: (_) {}));

    controller.onReady();
    await pumpEventQueue();

    expect(api.pages, [0, 1]);
    expect(controller.filteredHosts, hasLength(503));
    expect(controller.filteredHosts.last.id, 503);
  });

  test('a short first page needs no further request', () async {
    final api = Get.put<ApiClient>(_Api(12)) as _Api;
    final controller = Get.put(HostSelectionController(onHostSelected: (_) {}));

    controller.onReady();
    await pumpEventQueue();

    expect(api.pages, [0]);
    expect(controller.filteredHosts, hasLength(12));
  });
}
