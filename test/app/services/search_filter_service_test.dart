
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await GetStorage.init(SearchFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await GetStorage(SearchFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  test('existing saved filters retain defaults for new date and recruitment options', () async {
    await GetStorage(SearchFilterService.storageBoxName).write('filter', {
      'categories': ['세미나'],
      'showEnded': false,
    });
    final service = Get.put(SearchFilterService());
    expect(service.filter.recruitment, RecruitmentFilter.all);
    expect(service.filter.eventDateFrom, isNull);
    expect(service.filter.recruitmentDateTo, isNull);
    expect(service.filter.categories, {'세미나'});
    expect(service.filter.showEnded, isFalse);
  });

  test('a saved volunteering category is dropped: it has its own list now', () async {
    await GetStorage(SearchFilterService.storageBoxName).write('filter', {
      'categories': ['봉사', '세미나'],
    });
    expect(Get.put(SearchFilterService()).filter.categories, {'세미나'});

    Get.reset();
    await GetStorage(SearchFilterService.storageBoxName).write('filter', {
      'categories': ['봉사'],
    });
    final service = Get.put(SearchFilterService());
    expect(service.filter.categories, isEmpty);
    expect(service.hasFilterChanges(), isFalse);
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
