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

  test('the state says whether the roster may be read, once it can be', () {
    AssistantStatus status(Map<String, Object?> json) =>
        AssistantStatus.fromJson({'available': true, ...json});

    expect(status({}).dutyAccess, isNull, reason: 'a server without rosters');
    expect(status({'dutyAccess': false}).dutyAccess, isFalse);
    final allowed = status({'dutyAccess': true});
    expect(allowed.dutyAccess, isTrue);
    expect(allowed.copyWith(runningTurnId: 3).dutyAccess, isTrue);
    expect(allowed.copyWith(dutyAccess: false).dutyAccess, isFalse);
  });

  test('a card with a no of its own holds the answer back', () {
    Object? card({Object? cancel}) => {
      'type': 'confirm',
      'text': '근무표를 읽어도 될까요?',
      'actions': [
        {'label': '읽어도 돼요', 'actionId': 'action-0001', 'style': 'primary'},
      ],
      'cancel': ?cancel,
    };
    final asking = TurnPart.fromJson(
      card(cancel: {'label': '안 할래요', 'actionId': 'action-0002'}),
    );
    expect(asking, isA<ConfirmPart>());
    expect((asking! as ConfirmPart).cancel?.label, '안 할래요');
    expect(asking.holdsAnswer, isTrue);
    expect(TurnPart.fromJson(card())!.holdsAnswer, isFalse);
    expect(
      TurnPart.fromJson({'type': 'confirm', 'text': '지울까요?', 'actions': []}),
      isA<TextPart>(),
      reason: 'nothing to say yes with',
    );

    AssistantHistoryItem item(String status) => AssistantHistoryItem(
      turnId: 1,
      clientMessageId: 'c-1',
      userText: '질문',
      status: status,
      parts: [asking],
    );
    expect(item('COMPLETED').waiting, isTrue);
    expect(item('RUNNING').waiting, isFalse, reason: 'it is still coming');
  });

  test('what to ask next comes with an answer, unless there is nothing', () {
    final part = TurnPart.fromJson({
      'type': 'suggestions',
      'items': [
        {'label': '다음 긴 오프', 'text': '다음 긴 오프는 언제야?'},
        {'label': ''},
      ],
    });
    expect(part, isA<SuggestionsPart>());
    final items = (part! as SuggestionsPart).items;
    expect(items.single.label, '다음 긴 오프');
    expect(items.single.text, '다음 긴 오프는 언제야?');
    expect(TurnPart.fromJson({'type': 'suggestions', 'items': []}), isNull);
  });

  test('a button says when its question is to be sent once more', () {
    AssistantActionResult read(Map<String, Object?> json) =>
        AssistantActionResult.fromJson({'status': 'DONE', ...json}, 'a-1');
    expect(read({}).resendsQuestion, isFalse);
    expect(read({'resendQuestion': true}).resendsQuestion, isTrue);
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
