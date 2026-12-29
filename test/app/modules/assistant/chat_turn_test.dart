import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:flutter_test/flutter_test.dart';

const _widget = WidgetPart({'v': 1, 'id': 'w_calc'}, '계산기');

void main() {
  test('what a slot kept follows the kind of part in it', () {
    final turn = ChatTurn(clientMessageId: 'c-1', userText: '질문', live: true);
    turn.applySnapshot(
      turnId: 1,
      createdAt: null,
      statusText: null,
      parts: const {0: TextPart('앞'), 1: _widget},
    );
    final memo = RevealMemo()..shown = 1;
    final runtime = Object();
    turn.partState
      ..[0] = memo
      ..[1] = runtime;

    // Joined again: the same parts, the text grown.
    turn.applySnapshot(
      turnId: 1,
      createdAt: null,
      statusText: null,
      parts: const {0: TextPart('앞부분'), 1: _widget},
    );
    expect(turn.partState[0], same(memo));
    expect(turn.partState[1], same(runtime));

    // The history leaves the text out, so the widget moves up a slot.
    turn.absorb(
      const AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: '질문',
        status: 'COMPLETED',
        parts: [_widget],
      ),
    );
    expect(turn.partState, isEmpty);
  });

  group('an answer that waits on the user', () {
    const card = ConfirmPart(
      text: '근무표를 읽어도 될까요?',
      actions: [
        ConfirmAction(label: '읽어도 돼요', actionId: 'a-1', style: 'primary'),
      ],
      cancel: ConfirmAction(label: '안 할래요', actionId: 'a-2', style: 'danger'),
    );
    late ChatTurn turn;

    setUp(() {
      turn = ChatTurn(clientMessageId: 'c-3', userText: '질문')
        ..applySnapshot(
          turnId: 3,
          createdAt: null,
          statusText: null,
          parts: const {0: TextPart('잠깐만요.'), 1: card},
        );
      expect(turn.waiting, isFalse, reason: 'it is still coming');
      turn
        ..finish('COMPLETED')
        ..partState[0] = RevealMemo()
        ..shown.addAll(['question', 'part-1', 'done']);
      expect(turn.waiting, isTrue);
    });

    test('shows as it was until it goes on, and then starts anew', () {
      turn.resume();
      expect((turn.running, turn.resuming, turn.waiting), (true, true, false));
      expect(turn.partAt(1), card);
      expect(turn.shown, contains('part-1'));
      expect(turn.growingSlot, isNull);

      turn.applySnapshot(
        turnId: 3,
        createdAt: null,
        statusText: '근무표를 보고 있어요',
        parts: const {},
      );
      expect((turn.running, turn.resuming), (true, false));
      expect(turn.parts, isEmpty);
      expect(turn.partState, isEmpty);
      expect(turn.shown, {'question'});
      expect(turn.live, isTrue, reason: 'it comes in while the chat is open');
      expect(turn.activity, '근무표를 보고 있어요');
    });

    test('waits again when it does not go on', () {
      turn
        ..resume()
        ..waitAgain();
      expect((turn.waiting, turn.resuming), (true, false));
      expect(turn.outcome, 'COMPLETED');
      expect(turn.partAt(0), isA<TextPart>());
    });

    test('goes on for a yes given elsewhere', () {
      turn.goOn();
      expect(turn.running, isTrue);
      expect(turn.parts, isEmpty);
      expect(turn.activity, '생각하고 있어요');
      expect(turn.live, isTrue);
    });

    test('keeps the reply to a no in place of the card', () {
      turn.settle(1, '알겠어요. 읽지 않을게요.');
      expect(turn.waiting, isFalse);
      expect(turn.canRate, isTrue);
      expect(turn.answerText, '잠깐만요.\n\n알겠어요. 읽지 않을게요.');
    });
  });

  test('what to ask next is no answer in itself', () {
    const next = AssistantSuggestion(label: '내일 근무', text: '내일 근무가 뭐야?');
    final turn = ChatTurn(clientMessageId: 'c-4', userText: '질문')
      ..setPart(0, const SuggestionsPart([next]));
    expect(turn.hasVisibleOutput, isFalse);
    expect(turn.activity, isNotNull);
    turn
      ..setPart(0, const TextPart('5번이에요'))
      ..setPart(1, const SuggestionsPart([next]))
      ..finish('COMPLETED');
    expect(turn.answerText, '5번이에요');
    expect(turn.suggestions, [next]);
  });

  test(
    'a step that changes bookmarks or alerts counts however it is worded',
    () {
      ChatTurn after(String status) =>
          ChatTurn(clientMessageId: 'c-2', userText: '질문')..setStatus(status);

      // As the server words them now.
      expect(after('북마크를 정리하고 있어요').touchedBookmarks, isTrue);
      expect(after('알림을 설정하고 있어요').touchedAlerts, isTrue);
      expect(after('알림 해지를 준비하고 있어요').touchedAlerts, isTrue);
      // Worded anew.
      expect(after('북마크에 담고 있어요').touchedBookmarks, isTrue);
      expect(after('새 글 구독을 만들고 있어요').touchedAlerts, isTrue);
      // Looking changes nothing.
      for (final status in [
        '북마크를 확인하고 있어요',
        '알림 구독을 확인하고 있어요',
        '북마크를 살펴보고 있어요',
        '채용 공고를 찾고 있어요',
      ]) {
        final turn = after(status);
        expect(
          turn.touchedBookmarks || turn.touchedAlerts,
          isFalse,
          reason: status,
        );
      }
      expect(after('기억해 두고 있어요').touchedMemory, isTrue);
    },
  );
}
