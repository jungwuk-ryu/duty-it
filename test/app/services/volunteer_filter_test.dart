import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocalBox.init(VolunteerFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await LocalBox(VolunteerFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  const picked = VolunteerFilter(
    eligibility: VolunteerEligibility.nursingStudent,
    categories: {VolunteerCategory.care, VolunteerCategory.nursing},
    regions: {WorkRegion.seoul, WorkRegion.gyeonggi},
    weekdays: {Weekday.saturday, Weekday.sunday},
    timeSlots: {VolunteerTimeSlot.morning},
    online: false,
    includeUpcoming: false,
  );

  group('the filter', () {
    test('says each condition in its plainest form', () {
      final plain = const VolunteerFilter(
        categories: VolunteerCategory.defaultFeed,
        regions: {WorkRegion.unknown, WorkRegion.busan},
        weekdays: {...Weekday.values},
        timeSlots: {...VolunteerTimeSlot.values},
      ).normalized();
      expect(plain.categories, isEmpty);
      expect(plain.effectiveCategories, VolunteerCategory.defaultFeed);
      expect(plain.regions, {WorkRegion.busan});
      expect(plain.weekdays, isEmpty);
      expect(plain.timeSlots, isEmpty);
      expect(plain.hasChanges, isTrue);
      expect(const VolunteerFilter().hasChanges, isFalse);
    });

    test('is stored and read back as it was', () {
      expect(VolunteerFilter.fromJson(picked.toJson()), picked);
      expect(
        VolunteerFilter.fromJson(picked.toJson()).hashCode,
        picked.hashCode,
      );
      expect(
        VolunteerFilter.fromJson(const {
          'eligibility': 'SOMEONE',
          'categories': ['NURSING', 'GONE'],
          'regions': ['seoul', 'atlantis'],
          'weekdays': ['HOLIDAY'],
          'online': true,
        }),
        const VolunteerFilter(
          categories: {VolunteerCategory.nursing},
          regions: {WorkRegion.seoul},
          online: true,
        ),
      );
    });

    test('tells online and in person apart from either', () {
      final online = const VolunteerFilter().copyWith(online: () => true);
      expect(online.online, isTrue);
      expect(online.copyWith(online: () => null).online, isNull);
      expect(online.copyWith(includeUpcoming: false).online, isTrue);
    });
  });

  group('the service', () {
    test('keeps the filter across immediate service restarts', () {
      final service = Get.put(VolunteerFilterService());
      service.updateFilter(picked);
      Get.reset();
      expect(Get.put(VolunteerFilterService()).filter, picked);
    });

    test('keeps an unreadable filter on disk', () async {
      await LocalBox(VolunteerFilterService.storageBoxName)
          .write('filter', 'not a filter');
      final service = Get.put(VolunteerFilterService());
      expect(service.filter, const VolunteerFilter());
      expect(
        LocalBox(VolunteerFilterService.storageBoxName).read('filter'),
        'not a filter',
      );
    });

    test('one changed field does not invalidate the entire filter', () async {
      final box = LocalBox(VolunteerFilterService.storageBoxName);
      final saved = {...picked.toJson(), 'online': 'unknown'};
      await box.write('filter', saved);

      final service = Get.put(VolunteerFilterService());
      expect(service.filter, picked.copyWith(online: () => null));
      expect(box.read('filter'), saved);
    });

    test('resets to the nursing-related default', () {
      final service = Get.put(VolunteerFilterService());
      service.updateFilter(picked);
      expect(service.hasFilterChanges, isTrue);
      service.resetFilter();
      expect(service.filter, const VolunteerFilter());
      expect(service.hasFilterChanges, isFalse);
    });
  });

  group('the filter page', () {
    late VolunteerFilterService service;
    late VolunteerFilterViewController page;

    setUp(() {
      service = Get.put(VolunteerFilterService());
      page = Get.put(VolunteerFilterViewController());
    });

    test('shows the default categories picked and keeps one', () {
      expect(page.isCategoryShown(VolunteerCategory.nursing), isTrue);
      expect(page.isCategoryShown(VolunteerCategory.care), isFalse);

      page.toggleCategory(VolunteerCategory.care);
      expect(page.draft.categories, {
        ...VolunteerCategory.defaultFeed,
        VolunteerCategory.care,
      });
      page.toggleCategory(VolunteerCategory.care);
      expect(page.draft.categories, isEmpty);

      page.toggleCategory(VolunteerCategory.nursing);
      page.toggleCategory(VolunteerCategory.medicalSite);
      expect(page.draft.categories, {VolunteerCategory.healthCampaign});
      page.toggleCategory(VolunteerCategory.healthCampaign);
      expect(page.draft.categories, {VolunteerCategory.healthCampaign});
    });

    test('picks days and times, and every one is none', () {
      for (final day in Weekday.values) {
        page.toggleWeekday(day);
      }
      expect(page.draft.weekdays, isEmpty);
      page.toggleWeekday(Weekday.monday);
      expect(page.draft.weekdays, {Weekday.monday});
      page.clearWeekdays();
      expect(page.draft.weekdays, isEmpty);

      page.toggleTimeSlot(VolunteerTimeSlot.evening);
      expect(page.draft.timeSlots, {VolunteerTimeSlot.evening});
      page.clearTimeSlots();
      expect(page.draft.timeSlots, isEmpty);
    });

    test('changes nothing until applied', () {
      page.selectEligibility(VolunteerEligibility.nurse);
      page.toggleRegion(WorkRegion.seoul);
      page.selectOnline(true);
      page.includeUpcoming = false;
      expect(service.filter, const VolunteerFilter());

      page.apply();
      expect(
        service.filter,
        const VolunteerFilter(
          eligibility: VolunteerEligibility.nurse,
          regions: {WorkRegion.seoul},
          online: true,
          includeUpcoming: false,
        ),
      );

      page.reset();
      expect(page.draft, const VolunteerFilter());
      expect(service.filter.hasChanges, isTrue);
    });
  });
}
