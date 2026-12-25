import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rules the widgets on iOS and Android follow too. Their own tests read
/// the same file.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/home_widgets.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  List<Map<String, dynamic>> cases(String name) =>
      (fixture[name] as List).cast<Map<String, dynamic>>();

  WidgetDate date(Map<String, dynamic> json) => WidgetDate(
    WidgetDateKind.values.byName(json['kind'] as String),
    DateTime.parse('${json['at']}Z'),
    until: json['until'] == null ? null : DateTime.parse('${json['until']}Z'),
  );

  WidgetScheduleItem item(Map<String, dynamic> json) => WidgetScheduleItem(
    isEvent: json['kind'] == 'event',
    id: json['id'] as int,
    title: json['title'] as String,
    dates: [
      for (final value in (json['dates'] as List).cast<Map<String, dynamic>>())
        date(value),
    ],
  );

  test('facility types', () {
    for (final value in cases('facilities')) {
      expect(
        FacilityType.of(
          company: value['company'] as String,
          title: value['title'] as String,
          industry: value['industry'] as String,
        ).code,
        value['expected'],
        reason: '$value',
      );
    }
  });

  test('titles and names', () {
    for (final value in cases('titles')) {
      expect(
        WidgetText.cleanTitle(
          value['title'] as String,
          value['owner'] as String,
        ),
        value['expected'],
      );
    }
    for (final value in cases('eventTitles')) {
      expect(
        WidgetText.eventTitle(
          value['title'] as String,
          value['host'] as String,
        ),
        value['expected'],
      );
    }
    for (final value in cases('organizations')) {
      expect(
        WidgetText.organization(value['name'] as String),
        value['expected'],
      );
    }
  });

  test('region names', () {
    for (final value in cases('regions')) {
      final codes = value['codes'] as String;
      final regions = {
        for (final code in codes.split(','))
          if (code.isNotEmpty) WorkRegion.values.byName(code.toLowerCase()),
      };
      expect(WidgetRegions.label(regions), value['expected'], reason: codes);
    }
    expect(
      WidgetRegions.codes({WorkRegion.incheon, WorkRegion.seoul}),
      'SEOUL,INCHEON',
    );
  });

  test('an event becomes its dates', () {
    for (final value in cases('events')) {
      final event = Event.fromJson(value['json'] as Map<String, dynamic>);
      expect(WidgetScheduleItem.fromEvent(event).toJson(), {
        'kind': 'event',
        ...value['expected'] as Map<String, dynamic>,
      }, reason: value['name'] as String);
    }
  });

  test('the date shown next', () {
    for (final value in cases('nextDates')) {
      final next = WidgetScheduleItem(
        isEvent: true,
        id: 1,
        title: '',
        dates: [
          for (final json
              in (value['dates'] as List).cast<Map<String, dynamic>>())
            date(json),
        ],
      ).next(DateTime.parse(value['now'] as String));
      expect(
        next == null
            ? null
            : {
                'kind': next.date.kind.name,
                'days': next.daysLeft,
                'ongoing': next.isOngoing,
                'day': next.dayText,
                'time': next.timeText,
              },
        value['expected'],
        reason: value['name'] as String,
      );
    }
  });

  test('dates to come, then events under way, then no deadline', () {
    final order = fixture['order'] as Map<String, dynamic>;
    final schedule = WidgetSchedule.of([
      for (final json in (order['items'] as List).cast<Map<String, dynamic>>())
        item(json),
    ], now: DateTime.parse(order['now'] as String));
    expect(schedule.items.map((item) => item.id), order['expected']);
    expect(schedule.hasPast, isTrue);
    expect(schedule.isCut, isFalse);
  });

  test('a posting names its workplace, kind and deadline', () {
    for (final value in cases('postings')) {
      final job = JobPosting.fromJson(value['json'] as Map<String, dynamic>);
      final expected = value['expected'] as Map<String, dynamic>;
      expect(job.facilityType.code, expected['facility']);
      expect(
        WidgetText.cleanTitle(job.title, job.companyName),
        expected['title'],
      );
      expect(
        WidgetText.organization(job.companyName),
        expected['organization'],
      );
      expect(
        job.deadline?.toIso8601String().substring(0, 16),
        expected['deadline'],
      );
      expect(WidgetText.openEnd(job), expected['openEnd']);
    }
  });

  test('a posting title leads with the workplace only if it has none', () {
    for (final (title, company, expected) in [
      ('[고래요양원] 간호사 모집', '고래요양원', '고래요양원 간호사 모집'),
      ('간호사 모집', '의료법인 성심의료재단', '성심의료재단 간호사 모집'),
      ('요양병원 간호사 구인', '온요양병원', '온요양병원 요양병원 간호사 구인'),
      ('제일조은병원 수술실PA 채용', '의료법인태성의료재단', '제일조은병원 수술실PA 채용'),
      ('여수 더블탑정형외과에서 간호사 모집', '더블탑 정형외과 의원', '여수 더블탑정형외과에서 간호사 모집'),
      ('정신건강의학과병원 병동 간호사', '연세하늘병원', '연세하늘병원 정신건강의학과병원 병동 간호사'),
      ('간호사 모집', '', '간호사 모집'),
    ]) {
      expect(WidgetText.jobTitle(title, company), expected);
    }
  });

  group('the summary', () {
    final now = DateTime.parse('2026-12-16T10:00:00+09:00');
    WidgetScheduleItem job(int id, {DateTime? closes}) => WidgetScheduleItem(
      isEvent: false,
      id: id,
      title: '공고 $id',
      dates: [if (closes != null) WidgetDate(WidgetDateKind.closes, closes)],
    );

    test('keeps the nearest thirty', () {
      final schedule = WidgetSchedule.of([
        for (var i = 40; i > 0; i--)
          job(i, closes: DateTime.utc(2026, 12, 16 + i)),
      ], now: now);
      expect(schedule.items.map((item) => item.id), [
        for (var i = 1; i <= 30; i++) i,
      ]);
      expect(schedule.isCut, isTrue);
    });

    test('holds nothing but ids, titles and dates', () {
      final schedule = WidgetSchedule.of([
        job(1, closes: DateTime.utc(2026, 12, 17)),
      ], now: now);
      expect(jsonDecode(jsonEncode(schedule.toJson())), {
        'version': 1,
        'savedAt': '2026-12-16T01:00:00.000Z',
        'isSignedIn': true,
        'hasPast': false,
        'isCut': false,
        'items': [
          {
            'kind': 'job',
            'id': 1,
            'title': '공고 1',
            'dates': [
              {'kind': 'closes', 'at': '2026-12-17T00:00'},
            ],
          },
        ],
      });
    });

    test('names the next bookmark only while one is to come', () {
      expect(
        WidgetSchedule.of([
          job(1),
          job(2, closes: DateTime.utc(2026, 12, 17)),
        ], now: now).upcoming(now)?.id,
        2,
      );
      expect(WidgetSchedule.of([job(1)], now: now).upcoming(now), isNull);
      expect(WidgetSchedule.signedOut(now: now).upcoming(now), isNull);
    });
  });
}
