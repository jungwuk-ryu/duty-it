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
}
