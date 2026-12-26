import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  @override
  Future<EventTypeListAnswer> getEventTypes({String? etag}) async =>
      const EventTypesUnavailable();
}

EventTypeCatalog _list(List<String> codes) => EventTypeCatalog.listed([
  for (final (index, code) in codes.indexed)
    EventTypeInfo(code: code, name: code, displayOrder: index),
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EventTypeCatalogService types;

  setUpAll(() async {
    await LocalBox.init(SearchFilterService.storageBoxName);
    await LocalBox.init(EventTypeCatalogService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(SearchFilterService.storageBoxName).erase();
    await LocalBox(EventTypeCatalogService.storageBoxName).erase();
    types = Get.put(EventTypeCatalogService(api: _Api()));
    await pumpEventQueue();
  });

  tearDown(() async {
    await Get.delete<EventTypeCatalogService>(force: true);
    Get.reset();
  });

  Future<SearchFilterService> start(Set<String> saved) async {
    await LocalBox(SearchFilterService.storageBoxName)
        .write('filter', SearchFilter(typeCodes: saved).toJson());
    return Get.put(SearchFilterService());
  }

  test('types missing from the server list leave the active filter', () async {
    types.catalogRx.value = _list(['CONFERENCE', 'INTERNSHIP', 'ETC']);
    final service = await start({'SEMINAR', 'INTERNSHIP'});
    expect(service.filter.typeCodes, {'INTERNSHIP'});
    expect(
      service.typeQuery,
      const EventTypeQuery(['INTERNSHIP'], exact: true),
    );

    var reloads = 0;
    ever(service.filterRx, (_) => reloads++);
    types.catalogRx.value = _list(['CONFERENCE', 'ETC']);
    expect(service.filter.typeCodes, isEmpty);
    expect(service.hasFilterChanges(), isFalse);
    expect(reloads, 1);
  });

  test('the built-in types never remove a choice', () async {
    final service = await start({'SEMINAR', 'INTERNSHIP'});
    expect(service.filter.typeCodes, {'SEMINAR', 'INTERNSHIP'});
    expect(service.typeQuery, const EventTypeQuery(['SEMINAR'], exact: false));

    types.catalogRx.value = _list(['SEMINAR', 'INTERNSHIP']);
    expect(service.filter.typeCodes, {'SEMINAR', 'INTERNSHIP'});
    expect(
      service.typeQuery,
      const EventTypeQuery(['SEMINAR', 'INTERNSHIP'], exact: true),
    );
  });

  test('a temporary omission cannot erase the chosen type', () async {
    types.catalogRx.value = _list(['SEMINAR', 'INTERNSHIP']);
    final service = await start({'INTERNSHIP'});
    types.catalogRx.value = _list(['SEMINAR']);
    expect(service.filter.typeCodes, isEmpty);

    service.updateFilter(service.filter.copyWith(showEnded: false));
    final box = LocalBox(SearchFilterService.storageBoxName);
    expect(box.read<Map>('filter')?['typeCodes'], ['INTERNSHIP']);
    types.catalogRx.value = _list(['SEMINAR', 'INTERNSHIP']);
    expect(service.filter.typeCodes, {'INTERNSHIP'});
    expect(service.filter.showEnded, isFalse);

    types.catalogRx.value = _list(['SEMINAR']);
    service.resetFilter(false);
    types.catalogRx.value = _list(['SEMINAR', 'INTERNSHIP']);
    expect(service.filter.typeCodes, isEmpty);
  });

  test(
    'a changed list reads chosen types again, and leaves no choice alone',
    () async {
      types.catalogRx.value = _list(['SEMINAR', 'ETC']);
      final chosen = await start({'SEMINAR'});
      var reloads = 0;
      ever(chosen.filterRx, (_) => reloads++);
      types.catalogRx.value = _list(['SEMINAR', 'WEBINAR', 'ETC']);
      expect(reloads, 1);
      expect(chosen.filter.typeCodes, {'SEMINAR'});

      chosen.updateFilter(const SearchFilter());
      reloads = 0;
      types.catalogRx.value = _list(['SEMINAR', 'ETC']);
      expect(reloads, 0);
    },
  );

  test('a chosen type the app does not offer is not a narrowing', () async {
    final service = await start({'INTERNSHIP'});
    expect(service.typeQuery.codes, isEmpty);
    expect(service.hasFilterChanges(), isFalse);
  });
}
