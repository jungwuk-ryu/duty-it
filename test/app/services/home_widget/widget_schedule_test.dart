import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

/// Noon in Korea on December 29th 2026.
final _noon = DateTime.parse('2026-12-29T12:00:00+09:00');

WidgetScheduleItem _event(
  int id, {
  String? closes,
  String? opens,
  String? starts,
}) => WidgetScheduleItem.fromEvent(
  Event.fromJson({
    'id': id,
    'title': '행사 $id',
    'recruitmentStartAt': ?opens,
    'recruitmentEndAt': ?closes,
    'startAt': ?starts,
  }),
);

WidgetScheduleItem _job(int id, {String until = ''}) =>
    WidgetScheduleItem.fromJob(
      JobPosting(
        id: id,
        title: '공고 $id',
        companyName: '가나대학교병원',
        receiptCloseDt: until,
      ),
    );

WidgetSchedule _of(List<WidgetScheduleItem> items) =>
    WidgetSchedule.of(items, now: _noon);

List<String> _closing(WidgetSchedule schedule, [DateTime? now]) => [
  for (final (item, closes) in schedule.closing(now ?? _noon))
    '${item.isEvent ? '행사' : '공고'} ${item.id} '
        '${WidgetDayText.relative(closes.daysLeft)}'
        '${closes.timeText.isEmpty ? '' : ' ${closes.timeText}'}',
];

void main() {
  test('tells what still takes applications, the next to close first', () {
    final schedule = _of([
      _event(1, closes: '2027-01-08T23:59:00', starts: '2027-01-20T10:00:00'),
      _event(2, closes: '2026-12-29T18:00:00'),
      _job(3, until: '20261229'),
      _job(4, until: '20270102'),
      _event(5, opens: '2027-01-05T09:00:00', closes: '2027-01-12T17:00:00'),
    ]);
    expect(_closing(schedule), [
      '행사 2 오늘 18:00',
      '공고 3 오늘',
      '공고 4 D-4',
      '행사 1 D-10',
      '행사 5 D-14 17:00',
    ]);
  });

  test('says nothing of what is over or has no last day', () {
    final schedule = _of([
      _event(1, closes: '2026-12-28T23:59:00', starts: '2027-01-20T10:00:00'),
      _event(2, closes: '2026-12-29T11:59:00', starts: '2026-12-29T13:00:00'),
      _event(3, starts: '2027-01-02T10:00:00'),
      _job(4),
    ]);
    expect(schedule.bookmarks, hasLength(4));
    expect(_closing(schedule), isEmpty);
  });

  test('goes by the hour, and by the whole day where there is none', () {
    final schedule = _of([
      _event(1, closes: '2026-12-29T18:00:00'),
      _job(2, until: '20261229'),
    ]);
    DateTime at(String time) => DateTime.parse('$time+09:00');
    expect(_closing(schedule, at('2026-12-29T17:59:00')), hasLength(2));
    expect(_closing(schedule, at('2026-12-29T18:00:00')), ['공고 2 오늘']);
    expect(_closing(schedule, at('2026-12-29T23:59:00')), ['공고 2 오늘']);
    expect(_closing(schedule, at('2026-12-30T00:00:00')), isEmpty);
  });

  test('keeps for the app what the widget has no room for', () {
    final schedule = _of([
      for (var id = 1; id <= 35; id++) _job(id, until: '20270102'),
    ]);
    expect(schedule.isCut, isTrue);
    expect(schedule.items, hasLength(WidgetSchedule.maxItems));
    expect(schedule.toJson()['items'], hasLength(WidgetSchedule.maxItems));
    expect(schedule.closing(_noon), hasLength(35));
  });

  test('lets go of one bookmark, and not of another kind with its number', () {
    final schedule = _of([
      _event(1, closes: '2027-01-08T23:59:00'),
      _job(1, until: '20270102'),
    ]);
    expect(_closing(schedule.without((isEvent: true, id: 1))), ['공고 1 D-4']);
    expect(_closing(schedule.without((isEvent: false, id: 1))), ['행사 1 D-10']);
  });
}
