import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a server time without an offset is Korean time, not the phone\'s', () {
    final midnight = DateTime.utc(2026, 12, 21, 15);

    final quota = AssistantQuota.fromJson({
      'limit': 30,
      'used': 30,
      'remaining': 0,
      'resetsAt': '2026-12-22T00:00:00',
    })!;
    expect(quota.resetsAt!.isUtc, isTrue);
    expect(quota.resetsAt!.isAtSameMomentAs(midnight), isTrue);

    expect(asDateTime('2026-12-22T00:00')!.isAtSameMomentAs(midnight), isTrue);
    expect(
      asDateTime('2026-12-21T15:00:00Z')!.isAtSameMomentAs(midnight),
      isTrue,
    );
    expect(asDateTime('어제'), isNull);
    expect(asDateTime(''), isNull);
    expect(asDateTime(null), isNull);
  });
}
