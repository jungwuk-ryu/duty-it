import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an event says when it starts and ends, a shared day once', () {
    String when(String? start, String? end) => EntityItem(
      const EntityRef('event', 1),
      {'title': '간호 학술대회', 'startAt': start, 'endAt': end},
    ).facts.join();

    expect(
      when('2026-05-03T09:00:00', '2026-05-03T18:00:00'),
      '5월 3일 (일) 09:00 ~ 18:00',
    );
    expect(
      when('2026-05-03T09:00:00', '2026-05-04T18:00:00'),
      '5월 3일 (일) 09:00 ~ 5월 4일 (월) 18:00',
    );
    expect(when('2026-05-03', '2026-05-03'), '5월 3일 (일)');
    expect(when('2026-05-03', '2026-05-03T18:00:00'), '5월 3일 (일) ~ 18:00');
    // One that ends at midnight that day gives no time for it.
    expect(
      when('2026-05-03T09:00:00', '2026-05-03T00:00:00'),
      '5월 3일 (일) 09:00',
    );
    expect(
      when('2026-05-03T09:00:00', '2026-05-03T09:00:00'),
      '5월 3일 (일) 09:00',
    );
    expect(when('2026-05-03T09:00:00', null), '5월 3일 (일) 09:00');
    expect(when(null, '2026-05-03T18:00:00'), '5월 3일 (일) 18:00');
  });
}
