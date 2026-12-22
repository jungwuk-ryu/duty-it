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

  test('a turn of the history brings what was put in its widgets', () {
    final item = AssistantHistoryItem.fromJson({
      'turnId': 3,
      'clientMessageId': 'c-3',
      'userText': '퀴즈',
      'status': 'COMPLETED',
      'parts': <Object?>[],
      'widgetInputs': {
        'w_quiz': {
          'inputs': {
            'quizzes': {
              'root': {
                'answers': {'q1': 'X'},
                'index': 0,
                'finished': false,
              },
            },
          },
          'revision': 2,
          'updatedAt': '2026-12-22T09:00:00',
        },
        'w_broken': {'revision': 1},
        'w_odd': 'text',
      },
    })!;
    expect(item.widgetInputs.keys, ['w_quiz']);
    expect(item.widgetInputs['w_quiz']!.revision, 2);
    expect(item.widgetInputs['w_quiz']!.inputs.keys, ['quizzes']);

    final older = AssistantHistoryItem.fromJson({'turnId': 4})!;
    expect(older.widgetInputs, isEmpty, reason: 'from a server before them');
  });
}
