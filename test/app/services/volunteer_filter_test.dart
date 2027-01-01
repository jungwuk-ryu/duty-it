import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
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
    // Noon in Korea, on a Sunday.
    VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3);
    await LocalBox(VolunteerFilterService.storageBoxName).erase();
  });

  tearDown(() {
    VolunteerListing.clock = DateTime.now;
    Get.reset();
  });

  const picked = VolunteerFilter(
    eligibility: VolunteerEligibility.nursingStudent,
    categories: {VolunteerCategory.care, VolunteerCategory.nursing},
    regions: {WorkRegion.seoul, WorkRegion.gyeonggi},
    freeTime: VolunteerFreeTime(
      weekdays: {Weekday.saturday, Weekday.sunday},
      timeSlots: {VolunteerTimeSlot.morning},
    ),
    online: false,
    includeUpcoming: false,
  );
  final onDays = VolunteerFilter(
    freeTime: VolunteerFreeTime(
      days: {DateTime.utc(2026, 12, 31), DateTime.utc(2027, 1, 2)},
    ),
  );

  group('the filter', () {
    test('says each condition in its plainest form', () {
      final plain = const VolunteerFilter(
        categories: VolunteerCategory.defaultFeed,
        regions: {WorkRegion.unknown, WorkRegion.busan},
      ).normalized();
      expect(plain.categories, isEmpty);
      expect(plain.effectiveCategories, VolunteerCategory.defaultFeed);
      expect(plain.regions, {WorkRegion.busan});
      expect(plain.hasChanges, isTrue);
      expect(const VolunteerFilter().hasChanges, isFalse);
    });

    test('keeps one category at least', () {
      const none = VolunteerFilter();
      final wider = none.togglingCategory(VolunteerCategory.care);
      expect(wider.categories, {
        ...VolunteerCategory.defaultFeed,
        VolunteerCategory.care,
      });
      expect(wider.togglingCategory(VolunteerCategory.care), none);

      final one = none
          .togglingCategory(VolunteerCategory.nursing)
          .togglingCategory(VolunteerCategory.medicalSite);
      expect(one.categories, {VolunteerCategory.healthCampaign});
      expect(one.togglingCategory(VolunteerCategory.healthCampaign), one);
    });

    test('is stored and read back as it was', () {
      for (final filter in [picked, onDays]) {
        final restored = VolunteerFilter.fromJson(filter.toJson());
        expect(restored, filter);
        expect(restored.hashCode, filter.hashCode);
      }
      expect(
        VolunteerFilter.fromJson(const {
          'eligibility': 'SOMEONE',
          'categories': ['NURSING', 'GONE'],
          'regions': ['seoul', 'atlantis'],
          'days': ['someday'],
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

    test('is read from what 1.7.0 stored', () {
      expect(
        VolunteerFilter.fromJson(const {
          'eligibility': 'NURSE',
          'categories': <String>[],
          'regions': ['busan'],
          'weekdays': ['SATURDAY'],
          'timeSlots': ['EVENING'],
          'online': null,
          'includeUpcoming': true,
        }),
        const VolunteerFilter(
          eligibility: VolunteerEligibility.nurse,
          regions: {WorkRegion.busan},
          freeTime: VolunteerFreeTime(
            weekdays: {Weekday.saturday},
            timeSlots: {VolunteerTimeSlot.evening},
          ),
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

    test('lets go of the days that are over', () {
      Get.put(VolunteerFilterService()).updateFilter(onDays);
      Get.reset();
      // On New Year's Day.
      VolunteerListing.clock = () => DateTime.utc(2027, 1, 1, 3);
      final service = Get.put(VolunteerFilterService());
      expect(service.filter.freeTime.days, {DateTime.utc(2027, 1, 2)});
      expect(service.dropPassedDays(), isFalse);

      // The app is still open two days later.
      VolunteerListing.clock = () => DateTime.utc(2027, 1, 3, 3);
      expect(service.dropPassedDays(), isTrue);
      expect(service.filter, const VolunteerFilter());
    });

    test('days that were over do not come back for those picked next', () {
      const weekends = VolunteerFreeTime(
        weekdays: {Weekday.saturday, Weekday.sunday},
      );
      Get.put(VolunteerFilterService()).updateFilter(onDays);
      Get.reset();
      VolunteerListing.clock = () => DateTime.utc(2027, 1, 4, 3);
      Get.put(VolunteerFilterService())
          .updateFilter(const VolunteerFilter(freeTime: weekends));
      Get.reset();
      expect(Get.put(VolunteerFilterService()).filter.freeTime, weekends);
    });

    test('takes no day that is over', () {
      final service = Get.put(VolunteerFilterService());
      // From a page left open since the day before.
      VolunteerListing.clock = () => DateTime.utc(2027, 1, 2, 3);
      service.updateFilter(
        VolunteerFilter(
          freeTime: VolunteerFreeTime(
            days: {DateTime.utc(2027), DateTime.utc(2027, 1, 2)},
          ),
        ),
      );
      expect(service.filter.freeTime.days, {DateTime.utc(2027, 1, 2)});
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
}
