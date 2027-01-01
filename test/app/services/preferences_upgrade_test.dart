import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test(
    '1.6 settings and filters survive a 1.7 read and unrelated edits',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'preferences-upgrade-',
      );
      final previousFactory = LocalBox.storageFactory;
      LocalBox.storageFactory = (name) =>
          BoxStorage(name, directory: () async => directory);
      addTearDown(() async {
        LocalBox.storageFactory = previousFactory;
        await directory.delete(recursive: true);
      });

      // Literal GetStorage files from the 1.6 serializers. Building this with
      // the current models would not exercise the upgrade path.
      const settings = {
        'include_device_events': false,
        'event_sorting_type': 'eventStartSoon',
        'job_sorting_type': 'salary',
      };
      const events = {
        'categories': ['컨퍼런스/학술대회', '봉사', '세미나'],
        'host': {'id': 7, 'name': '간호협회', 'thumbnail': ''},
        'showEnded': false,
      };
      const jobs = {
        'careerFilters': ['noPreference', 'threeToFive'],
        'workRegions': ['SEOUL', 'JEJU'],
        'employmentTypes': ['CONTRACT'],
        'showClosed': false,
      };
      final files = {
        'appSettings': settings,
        'searchFilter': {'filter': events},
        'jobFilter': {'filter': jobs},
      };
      for (final MapEntry(:key, :value) in files.entries) {
        final encoded = jsonEncode(value);
        // An interrupted 1.6 write left only the backup readable.
        final primary = key == 'jobFilter' ? '{"filter":' : encoded;
        await File('${directory.path}/$key.gs').writeAsString(primary);
        await File('${directory.path}/$key.bak').writeAsString(encoded);
        expect(await LocalBox.init(key), isTrue);
      }
      await LocalBox.init(VolunteerFilterService.storageBoxName);

      final search = Get.put(SearchFilterService());
      final job = Get.put(JobFilterService());
      final volunteer = Get.put(VolunteerFilterService());
      final app = Get.put(AppSettingsService());
      expect(app.includeDeviceEvents.value, isFalse);
      expect(
        EventSortingType.fromName(app.eventSortingType.value),
        EventSortingType.eventStartSoon,
      );
      expect(
        JobSortingType.fromName(app.jobSortingType.value),
        JobSortingType.salary,
      );
      expect(app.locationConsent.value, isEmpty);
      expect(app.homeFeed.value, 'event');
      expect(ThemeModeService.stored().mode, ThemeMode.system);
      expect(search.filter.typeCodes, {'CONFERENCE', 'SEMINAR'});
      expect(search.filter.host?.id, 7);
      expect(search.filter.showEnded, isFalse);
      expect(job.filter.careerFilters, {
        JobCareerFilter.entry,
        JobCareerFilter.threeToFive,
      });
      expect(job.filter.workRegions, {WorkRegion.seoul, WorkRegion.jeju});
      expect(job.filter.employmentTypes, {JobEmploymentType.contract});
      expect(volunteer.hasFilterChanges, isFalse);

      app.calendarJobs.value = false;
      search.updateFilter(search.filter.copyWith(showEnded: true));
      job.updateFilter(job.filter.copyWith(shifts: {ShiftTime.night}));
      await Future.wait([for (final name in files.keys) LocalBox(name).save()]);

      // Read the files again independently of the in-memory services.
      Future<Map<String, dynamic>> reload(String name) =>
          LocalBox.storageFactory(name).load();
      expect(await reload('appSettings'), {
        ...settings,
        'calendar_jobs': false,
      });
      expect(await reload('searchFilter'), {
        'filter': {...events, 'showEnded': true},
      });
      expect(await reload('jobFilter'), {
        'filter': {
          ...jobs,
          'shifts': ['night'],
        },
      });
    },
  );
}
