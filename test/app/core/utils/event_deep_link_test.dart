import 'package:duty_it/app/core/utils/event_deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a bad initial link does not prevent opening older organizer links', () {
    for (final value in [
      'https://www.dutyit.net/visitEvent/%FF',
      'https://www.dutyit.net/visitEvent/81?openIn=%FF',
      'https://www.dutyit.net/visitEvent/81?openIn=app&openIn=web',
      'dutyit://events/%FF',
      'https://user@www.dutyit.net/visitEvent/81',
      'https://www.dutyit.net:8080/visitEvent/81',
    ]) {
      expect(eventLink(Uri.parse(value)), isNull, reason: value);
    }
    for (final suffix in ['', '/', '?utm_source=app', '?openIn=web']) {
      expect(
        eventLink(Uri.parse('https://www.dutyit.net/visitEvent/81$suffix')),
        (id: 81, inApp: false),
      );
    }
  });

  test(
    'opens canonical links and Safari app-button links for the same event',
    () {
      for (final value in [
        'https://www.dutyit.net/events/811',
        'https://www.dutyit.net/events/811/?utm_source=share#detail',
        'https://www.dutyit.net/events/00811',
        'dutyit://events/811',
        'dutyit://events/811/',
      ]) {
        expect(eventIdFromDeepLink(Uri.parse(value)), 811, reason: value);
      }
    },
  );

  test(
    'opens marked detail links through the already associated visitEvent path',
    () {
      for (final value in [
        'https://www.dutyit.net/visitEvent/811?openIn=app',
        'https://www.dutyit.net/visitEvent/811/?openIn=app&utm_source=share',
      ]) {
        expect(eventIdFromDeepLink(Uri.parse(value)), 811, reason: value);
      }
    },
  );

  test('ignores unrelated routes, malformed IDs, and untrusted hosts', () {
    for (final value in [
      'https://www.dutyit.net/events',
      'https://www.dutyit.net/events/0',
      'https://www.dutyit.net/events/-811',
      'https://www.dutyit.net/events/811.5',
      'https://www.dutyit.net/events/811/extra',
      'https://www.dutyit.net/events/9007199254740992',
      'https://www.dutyit.net/visitEvent/811',
      'https://www.dutyit.net/visitEvent/811?openIn=web',
      'https://www.dutyit.net/visitEvent/811?openIn=app&openIn=web',
      'https://www.dutyit.net/visitEvent/811?openIn=app&openIn=app',
      'https://www.dutyit.net/visitEvent/0?openIn=app',
      'https://www.dutyit.net/visitEvent/811/extra?openIn=app',
      'https://example.com/visitEvent/811?openIn=app',
      'https://www.dutyit.net/jobs/811',
      'http://www.dutyit.net/events/811',
      'https://example.com/events/811',
      'https://www.dutyit.net.evil.example/events/811',
      'https://user@www.dutyit.net/events/811',
      'https://www.dutyit.net:8080/events/811',
      'dutyit://jobs/811',
      'dutyit://events/811/extra',
      'dutyit://events:8080/811',
    ]) {
      expect(eventIdFromDeepLink(Uri.parse(value)), isNull, reason: value);
    }
  });
}
