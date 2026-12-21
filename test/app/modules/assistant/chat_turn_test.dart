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
