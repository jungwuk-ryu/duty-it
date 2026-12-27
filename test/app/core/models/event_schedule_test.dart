import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('events with an event period finish when the event ends', () {
    final start = DateTime(2026, 10, 1, 9);
    final end = DateTime(2026, 10, 2, 18);
    final deadline = DateTime(2026, 9, 20, 23, 59);
    final event = Event(
      id: 1,
      startAt: start,
      endAt: end,
      recruitmentEndAt: deadline,
    );
    expect(event.hasEventPeriod, isTrue);
    expect(event.finishesAt, end);
    expect(
      Event(id: 1, startAt: start, recruitmentEndAt: deadline).finishesAt,
      start,
    );
  });

  test(
    'contests without an event period finish at the recruitment deadline',
    () {
      final event = Event.fromJson({
        'id': 1017,
        'startAt': null,
        'endAt': null,
        'recruitmentStartAt': '2026-12-01T00:00:00',
        'recruitmentEndAt': '2026-12-20T23:59:00',
      });
      expect(event.hasEventPeriod, isFalse);
      expect(
        event.finishesAt?.seoulWallTime,
        DateTime.utc(2026, 12, 20, 23, 59),
      );
      expect(const Event(id: 1).finishesAt, isNull);
    },
  );

  group('an event has closed', () {
    // 12:00 on December 28 in Korea.
    final now = DateTime.utc(2026, 12, 28, 3);
    bool isClosed({String? from, String? until, String? start}) =>
        Event.fromJson({
          'id': 1,
          'recruitmentStartAt': from,
          'recruitmentEndAt': until,
          'startAt': start,
        }).isClosed(now: now);

    test('from its deadline on', () {
      const start = '2027-01-04T09:00:00';
      expect(isClosed(until: '2026-12-28T12:01:00', start: start), isFalse);
      expect(isClosed(until: '2026-12-28T12:00:00', start: start), isTrue);
      expect(isClosed(until: '2026-12-28T09:00:00'), isTrue);
    });

    test('from the day after a deadline that names only its day', () {
      expect(isClosed(until: '2026-12-28T00:00:00'), isFalse);
      expect(isClosed(until: '2026-12-28T23:59:00'), isFalse);
      expect(isClosed(until: '2026-12-27T00:00:00'), isTrue);
      expect(isClosed(until: '2026-12-27T23:59:00'), isTrue);
    });

    test('from its start on when it has no deadline', () {
      expect(isClosed(start: '2026-12-28T14:00:00'), isFalse);
      expect(isClosed(start: '2026-12-28T10:00:00'), isTrue);
      // One that does not say when it starts that day may still take some.
      expect(isClosed(start: '2026-12-28T00:00:00'), isFalse);
      expect(isClosed(start: '2026-12-27T00:00:00'), isTrue);
    });

    test('not before it opens, nor while nobody can tell', () {
      expect(isClosed(from: '2027-01-02T09:00:00'), isFalse);
      expect(
        isClosed(from: '2027-01-02T09:00:00', start: '2027-01-10T09:00:00'),
        isFalse,
      );
      expect(isClosed(), isFalse);
    });
  });
}
