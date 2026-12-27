import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocalBox.init(SearchFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(SearchFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  test('a 1.6 volunteer-only filter opens the new volunteer tab', () async {
    final settings = LocalBox(AppSettingsService.storageBoxName);
    await settings.erase();
    final events = LocalBox(SearchFilterService.storageBoxName);
    const legacy = {'categories': ['봉사'], 'host': null, 'showEnded': true};
    await events.write('filter', legacy);
    Get.put(SearchFilterService());
    final app = Get.put(AppSettingsService());
    expect(app.homeFeed.value, 'volunteer');
    expect(events.read('filter'), legacy);
    expect(settings.hasData('home_feed'), isFalse);

    app.homeFeed.value = 'event';
    Get.reset();
    Get.put(SearchFilterService());
    expect(Get.put(AppSettingsService()).homeFeed.value, 'event');
    expect(events.read('filter'), legacy);
  });

  test('a host or newer type selection keeps the events tab', () async {
    final settings = LocalBox(AppSettingsService.storageBoxName);
    await settings.erase();
    final events = LocalBox(SearchFilterService.storageBoxName);
    for (final extra in [
      {'host': {'id': 7, 'name': '간호협회', 'thumbnail': ''}},
      {'typeCodes': ['SEMINAR']},
      {'categories': ['봉사', '다른 유형']},
    ]) {
      await events.write('filter', {
        'categories': ['봉사'],
        ...extra,
      });
      Get.put(SearchFilterService());
      expect(Get.put(AppSettingsService()).homeFeed.value, 'event');
      Get.reset();
    }
  });

  test('existing saved filters retain defaults for new date and recruitment options', () async {
    await LocalBox(SearchFilterService.storageBoxName).write('filter', {
      'categories': ['세미나'],
      'showEnded': false,
    });
    final service = Get.put(SearchFilterService());
    expect(service.filter.recruitment, RecruitmentFilter.all);
    expect(service.filter.eventDateFrom, isNull);
    expect(service.filter.recruitmentDateTo, isNull);
    expect(service.filter.typeCodes, {'SEMINAR'});
    expect(service.filter.showEnded, isFalse);
  });

  test(
    'a saved volunteering type is dropped: it has its own list now',
    () async {
      await LocalBox(SearchFilterService.storageBoxName).write('filter', {
        'categories': ['봉사', '세미나'],
      });
      expect(Get.put(SearchFilterService()).filter.typeCodes, {'SEMINAR'});

      Get.reset();
      await LocalBox(SearchFilterService.storageBoxName).write('filter', {
        'typeCodes': ['VOLUNTEER'],
      });
      final service = Get.put(SearchFilterService());
      expect(service.filter.typeCodes, isEmpty);
      expect(service.hasFilterChanges(), isFalse);
    },
  );

  test('the events list asks for every type but volunteering', () async {
    final service = Get.put(SearchFilterService());
    final feed = service.feedTypeQuery;
    expect(feed.codes, hasLength(EventType.values.length - 1));
    expect(feed.codes, isNot(contains('VOLUNTEER')));
    // Bookmarks keep the volunteering events saved before.
    expect(service.typeQuery.codes, isEmpty);

    service.updateFilter(
      const SearchFilter(typeCodes: {'VOLUNTEER', 'WEBINAR'}),
    );
    expect(
      service.feedTypeQuery,
      const EventTypeQuery(['WEBINAR'], exact: false),
    );
  });

  test(
    'types saved by name before the server list become their codes',
    () async {
      await LocalBox(SearchFilterService.storageBoxName).write('filter', {
        'categories': ['컨퍼런스/학술대회', '연수', '없어진 유형', 3],
      });
      final service = Get.put(SearchFilterService());
      expect(service.filter.typeCodes, {'CONFERENCE', 'TRAINING'});
      expect(service.filter.toJson(), isNot(contains('categories')));
      expect(
        service.typeQuery,
        const EventTypeQuery(['CONFERENCE', 'TRAINING'], exact: false),
      );
    },
  );

  test(
    'date and recruiting filters restore from storage and reset completely',
    () async {
      final filter = SearchFilter(
        eventDateFrom: DateTime(2026, 11, 1),
        eventDateTo: DateTime(2026, 11, 30),
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateTo: DateTime(2026, 10, 31),
      );
      await LocalBox(SearchFilterService.storageBoxName)
          .write('filter', filter.toJson());
      final service = Get.put(SearchFilterService());
      expect(service.filter, filter);
      expect(service.hasFilterChanges(), isTrue);
      service.resetFilter(false);
      expect(service.filter, const SearchFilter());
      expect(service.hasFilterChanges(), isFalse);
      service.updateFilter(
        const SearchFilter(recruitment: RecruitmentFilter.withoutClosed),
      );
      expect(service.hasFilterChanges(), isTrue);
      expect(service.filter.includeFinished, isFalse);
    },
  );

  test(
    'falls back to default filter when cached payload is not a map',
    () async {
      final box = LocalBox(SearchFilterService.storageBoxName);
      await box.write('filter', 'broken');

      expect(() => Get.put(SearchFilterService()), returnsNormally);

      final service = Get.find<SearchFilterService>();
      expect(service.filter.typeCodes, isEmpty);
      expect(service.filter.host, isNull);
      expect(service.filter.showEnded, isTrue);
    },
  );

  test(
    'keeps valid conditions alongside an unreadable field',
    () async {
      final box = LocalBox(SearchFilterService.storageBoxName);
      await box.write('filter', {
        'typeCodes': 'wrong-type',
        'showEnded': false,
      });

      expect(() => Get.put(SearchFilterService()), returnsNormally);

      final service = Get.find<SearchFilterService>();
      expect(service.filter.typeCodes, isEmpty);
      expect(service.filter.host, isNull);
      expect(service.filter.showEnded, isFalse);
      expect(box.read<Map>('filter')?['typeCodes'], 'wrong-type');
    },
  );

  test('a choice of 신청 가능 becomes the one that took its place', () async {
    final box = LocalBox(SearchFilterService.storageBoxName);
    await box.write('filter', {'recruitment': 'open'});
    final service = Get.put(SearchFilterService());
    expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
    // An earlier version still reads what is saved now.
    expect(service.filter.toJson()['recruitment'], 'open');
  });

  test('invalid dates and hosts leave other filter choices intact', () async {
    final box = LocalBox(SearchFilterService.storageBoxName);
    final saved = {
      'typeCodes': ['SEMINAR', 1],
      'host': {'id': 'future'},
      'eventDateFrom': 'unreadable',
      'eventDateTo': '2026-12-01',
      'recruitment': 'open',
    };
    await box.write('filter', saved);
    final service = Get.put(SearchFilterService());
    expect(service.filter.eventDateFrom, isNull);
    expect(service.filter.eventDateTo, DateTime(2026, 12, 1));
    expect(service.filter.host, isNull);
    expect(service.filter.typeCodes, {'SEMINAR'});
    expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
    expect(box.read('filter'), saved);
  });
}
