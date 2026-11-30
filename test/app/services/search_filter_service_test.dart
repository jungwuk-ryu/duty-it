import 'dart:io';

import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  // Parallel test runs share the system temp root; a shared box file there
  // fails GetStorage's non-blocking lock in whichever run flushes second.
  final storage = Directory.systemTemp.createTempSync('duit-search-filter-');
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (methodCall) async {
          if (methodCall.method == 'getApplicationDocumentsDirectory') {
            return storage.path;
          }
          return null;
        });

    await GetStorage.init(SearchFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await GetStorage(SearchFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    storage.deleteSync(recursive: true);
  });

  test('existing saved filters retain defaults for new date and recruitment options', () async {
    await GetStorage(SearchFilterService.storageBoxName).write('filter', {
      'categories': ['봉사'],
      'showEnded': false,
    });
    final service = Get.put(SearchFilterService());
    expect(service.filter.recruitment, RecruitmentFilter.all);
    expect(service.filter.eventDateFrom, isNull);
    expect(service.filter.recruitmentDateTo, isNull);
    expect(service.filter.categories, {'봉사'});
    expect(service.filter.showEnded, isFalse);
  });

  test(
    'date and recruiting filters restore from storage and reset completely',
    () async {
      final filter = SearchFilter(
        eventDateFrom: DateTime(2026, 11, 1),
        eventDateTo: DateTime(2026, 11, 30),
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateTo: DateTime(2026, 10, 31),
      );
      await GetStorage(SearchFilterService.storageBoxName)
          .write('filter', filter.toJson());
      final service = Get.put(SearchFilterService());
      expect(service.filter, filter);
      expect(service.hasFilterChanges(), isTrue);
      service.resetFilter(false);
      expect(service.filter, const SearchFilter());
      expect(service.hasFilterChanges(), isFalse);
      service.updateFilter(
        const SearchFilter(recruitment: RecruitmentFilter.open),
      );
      expect(service.hasFilterChanges(), isTrue);
      expect(service.filter.includeFinished, isFalse);
    },
  );

  test('falls back to default filter when cached payload is not a map', () async {
    final box = GetStorage(SearchFilterService.storageBoxName);
    await box.write('filter', 'broken');

    expect(() => Get.put(SearchFilterService()), returnsNormally);

    final service = Get.find<SearchFilterService>();
    expect(service.filter.categories, isEmpty);
    expect(service.filter.host, isNull);
    expect(service.filter.showEnded, isTrue);
  });

  test('falls back to default filter when cached payload shape is invalid', () async {
    final box = GetStorage(SearchFilterService.storageBoxName);
    await box.write('filter', {
      'categories': 'wrong-type',
      'showEnded': true,
    });

    expect(() => Get.put(SearchFilterService()), returnsNormally);

    final service = Get.find<SearchFilterService>();
    expect(service.filter.categories, isEmpty);
    expect(service.filter.host, isNull);
    expect(service.filter.showEnded, isTrue);
  });
}
