import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/services/home_widget/widget_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  WidgetLink? parse(String link) => WidgetLink.parse(Uri.parse(link));

  test('opens an event or a posting', () {
    expect(
      parse('dutyit://events/12?from=schedule_small'),
      isA<WidgetEventLink>().having((link) => link.eventId, 'id', 12),
    );
    expect(
      parse('dutyit://jobs/34'),
      isA<WidgetJobLink>().having((link) => link.jobPostingId, 'id', 34),
    );
    expect(parse('dutyit://bookmarks'), isA<WidgetBookmarksLink>());
    expect(parse('dutyit://together'), isA<WidgetTogetherLink>());
    expect(parse('dutyit://wake/alarms'), isA<WidgetWakeLink>());
    expect(parse('dutyit://wake'), isNull);
  });

  test('opens the job list under the widget\'s conditions', () {
    final link = parse(
      'dutyit://jobs?region=SEOUL,GYEONGGI&facility=HOSPITAL&sort=closing',
    ) as WidgetJobListLink;
    expect(link.regions, {WorkRegion.seoul, WorkRegion.gyeonggi});
    expect(link.facilities, {FacilityType.hospital});
    expect(link.sort, JobSortingType.closingSoon);

    final all = parse('dutyit://jobs') as WidgetJobListLink;
    expect(all.regions, isEmpty);
    expect(all.facilities, isEmpty);
    expect(all.sort, JobSortingType.latest);
  });

  test('opens the calendar on a day', () {
    final link = parse(
      'dutyit://calendar?date=2026-12-17&bookmarks=1',
    ) as WidgetCalendarLink;
    expect(link.day, DateTime.utc(2026, 12, 17));
    expect(link.bookmarksOnly, isTrue);
    expect(
      (parse('dutyit://calendar?bookmarks=0') as WidgetCalendarLink).day,
      isNull,
    );
  });

  test('opens the roster, a day of it, or the way to put one in', () {
    (DateTime?, bool) duty(String link) {
      final duty = parse(link)! as WidgetDutyLink;
      return (duty.day, duty.adds);
    }

    expect(duty('dutyit://duty?from=duty_small'), (null, false));
    expect(
      duty('dutyit://duty?date=2027-01-02&from=duty_medium'),
      (DateTime.utc(2027, 1, 2), false),
    );
    expect(duty('dutyit://duty?add=1'), (null, true));
    expect(
      duty('dutyit://duty?date=2027-02-01&add=1'),
      (DateTime.utc(2027, 2), true),
    );
  });

  test('takes nothing it does not know', () {
    for (final link in [
      'dutyit://jobs/0',
      'dutyit://jobs/-3',
      'dutyit://jobs/12/34',
      'dutyit://jobs/abc',
      'dutyit://jobs/99999999999999999999',
      'dutyit://jobs?region=MARS',
      'dutyit://jobs?region=ETC',
      'dutyit://jobs?region=SEOUL,',
      'dutyit://jobs?facility=SPA',
      'dutyit://jobs?sort=salary',
      'dutyit://calendar',
      'dutyit://calendar?bookmarks=yes',
      'dutyit://calendar?date=2026-02-30&bookmarks=1',
      'dutyit://calendar?date=tomorrow&bookmarks=1',
      'dutyit://calendar?date=%FF&bookmarks=1',
      'dutyit://user@jobs/12',
      'dutyit://jobs:80/12',
      'dutyit://duty/12',
      'dutyit://together/12',
      'dutyit://duty?add=yes',
      'dutyit://duty?date=2026-02-30',
      'dutyit://settings',
      'https://jobs/12',
    ]) {
      expect(parse(link), isNull, reason: link);
    }
  });

  test('says which widget opened it, in known words only', () {
    String? source(String link) => WidgetLink.source(Uri.parse(link));
    expect(source('dutyit://jobs/34?from=new_jobs_medium'), 'new_jobs_medium');
    expect(source('dutyit://events/12?from=schedule_lock'), 'schedule_lock');
    expect(source('dutyit://duty?from=duty_large'), 'duty_large');
    expect(source('dutyit://duty?add=1&from=duty_notice'), 'duty_notice');
    expect(source('dutyit://together?from=together_lock'), 'together_lock');
    expect(source('dutyit://duty?from=schedule_large'), isNull);
    expect(source('dutyit://duty?from=together_medium'), isNull);
    expect(source('dutyit://events/12?from=hq@example.com'), isNull);
    expect(source('dutyit://events/12?from=%FF'), isNull);
    expect(source('dutyit://jobs/34?from=%E0'), isNull);
    expect(source('dutyit://events/12'), isNull);
    expect(source('dutyit://settings?from=schedule_small'), isNull);
    expect(
      source('https://www.dutyit.net/events/1?from=schedule_small'),
      isNull,
    );
  });
}
