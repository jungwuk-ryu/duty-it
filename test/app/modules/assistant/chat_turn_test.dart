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
}
