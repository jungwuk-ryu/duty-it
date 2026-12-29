import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

/// A server that takes buttons and answers them when told to.
class _Buttons implements AssistantBackend {
  final pressed = <String>[];
  late Completer<RequestResult<AssistantActionResult>> _answer;

  void reply(String message, {bool done = true}) {
    _answer.complete(
      RequestSuccess(
        AssistantActionResult(
          actionId: pressed.last,
          done: done,
          message: message,
          alreadyHandled: false,
        ),
      ),
    );
  }

  @override
  Future<RequestResult<AssistantActionResult>> runAction(String actionId) {
    pressed.add(actionId);
    return (_answer = Completer()).future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('a card that asks', () {
    late _Buttons server;
    late AssistantChatController chat;

    setUp(() {
      Get.testMode = true;
      server = _Buttons();
      chat = AssistantChatController(backend: server);
    });

    Future<ChatTurn> showCard(WidgetTester tester, ConfirmPart part) async {
      final turn = ChatTurn(clientMessageId: 'c-1', userText: '질문', turnId: 1)
        ..setPart(0, part);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: ListenableBuilder(
                listenable: turn,
                builder: (context, _) => switch (turn.partAt(0)) {
                  final ConfirmPart part => ConfirmCard(
                    turn: turn,
                    slot: 0,
                    part: part,
                    chat: chat,
                  ),
                  TextPart(:final text) => Text(text),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        ),
      );
      return turn;
    }

    CardButton button(WidgetTester tester, String label) =>
        tester.widget(find.widgetWithText(CardButton, label));

    testWidgets('waits on the reply once the answer has come that far', (
      tester,
    ) async {
      final turn = await showCard(
        tester,
        const ConfirmPart(
          text: '근무표를 읽어도 될까요?\n내 근무 종류와 시간만 읽어요.',
          actions: [
            ConfirmAction(label: '읽어도 돼요', actionId: 'yes', style: 'primary'),
          ],
          cancel: ConfirmAction(
            label: '안 할래요',
            actionId: 'no',
            style: 'danger',
          ),
        ),
      );
      expect(findText('근무표를 읽어도 될까요?'), findsOneWidget);
      expect(findText('내 근무 종류와 시간만 읽어요.'), findsOneWidget);
      expect(find.text('취소'), findsNothing);
      expect(button(tester, '읽어도 돼요').onPressed, isNull);
      expect(button(tester, '안 할래요').onPressed, isNull);

      turn.finish('COMPLETED');
      await tester.pump();
      expect(button(tester, '읽어도 돼요').tone, CardButtonTone.accent);
      expect(button(tester, '안 할래요').tone, CardButtonTone.neutral);
      await tester.tap(find.text('읽어도 돼요'));
      await tester.pump();
      expect(server.pressed, ['yes']);
      expect(button(tester, '읽어도 돼요').busy, isTrue);
      expect(button(tester, '안 할래요').onPressed, isNull);

      server.reply('이 버튼은 이미 지났어요', done: false);
      await tester.pump();
      await tester.pump();
      expect(find.text('이 버튼은 이미 지났어요'), findsOneWidget);
      expect(button(tester, '읽어도 돼요').busy, isFalse);

      await tester.tap(find.text('안 할래요'));
      await tester.pump();
      expect(server.pressed, ['yes', 'no']);
      expect(button(tester, '안 할래요').busy, isTrue);
      expect(find.text('이 버튼은 이미 지났어요'), findsNothing);
      server.reply('알겠어요. 읽지 않을게요.');
      await tester.pump();
      await tester.pump();
      expect(find.byType(ConfirmCard), findsNothing);
      expect(find.text('알겠어요. 읽지 않을게요.'), findsOneWidget);
    });

    testWidgets('leaves things as they are after a no of the app\'s own', (
      tester,
    ) async {
      const removal = ConfirmPart(
        text: '북마크 3개를 지울까요?',
        actions: [ConfirmAction(label: '지우기', actionId: 'rm', style: 'danger')],
      );
      await showCard(tester, removal);
      await tester.tap(find.text('취소'));
      await tester.pump();
      expect(server.pressed, isEmpty);
      expect(find.text('그대로 둘게요.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await showCard(tester, removal);
      await tester.tap(find.text('지우기'));
      await tester.pump();
      expect(server.pressed, ['rm']);
      expect(button(tester, '지우기 중').busy, isTrue);
      server.reply('북마크 3개를 지웠어요');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('북마크 3개를 지웠어요'), findsOneWidget);
    });
  });

  Future<void> show(WidgetTester tester, String title, String message) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SnoozeCard(title: title, message: message),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a refusal says under its title only what the title does not', (
    tester,
  ) async {
    await show(
      tester,
      '앗.. 지금은 요청을 처리할 수 없어요',
      '앗.. 지금은 요청을 처리할 수 없어요. 잠시 후 다시 시도해 주세요.',
    );

    expect(findText('앗.. 지금은 요청을 처리할 수 없어요'), findsOneWidget);
    expect(findText('잠시 후 다시 시도해 주세요.'), findsOneWidget);
  });

  testWidgets('the server\'s reason stays under the title, without its 앗', (
    tester,
  ) async {
    await show(
      tester,
      '앗.. 답을 만들지 못했어요',
      '앗.. 답을 만드는 중에 문제가 생겼어요. 잠시 후 다시 시도해 주세요.',
    );

    expect(findText('답을 만드는 중에 문제가 생겼어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    expect(findTextContaining('앗'), findsOneWidget);
  });

  testWidgets('a message that only repeats the title is left out', (
    tester,
  ) async {
    await show(tester, '지금은 AI 비서를 쓸 수 없어요', '지금은 AI 비서를 쓸 수 없어요.');

    expect(findTextContaining('AI 비서를 쓸 수 없어요'), findsOneWidget);
  });

  testWidgets('its buttons can be pressed by voice, but not while busy', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Future<void> show({required bool busy}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CardButton(label: '다시 시도', busy: busy, onPressed: () {}),
              MemoryChip(onTap: () {}),
            ],
          ),
        ),
      ),
    );
    await show(busy: false);
    expect(
      tester.getSemantics(find.bySemanticsLabel('다시 시도')),
      isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('기억한 내용 보기')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await show(busy: true);
    expect(
      tester.getSemantics(find.bySemanticsLabel('다시 시도')),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
    semantics.dispose();
  });

  test('a message that only starts like the title is kept whole', () {
    expect(
      SnoozeCard.bodyOf('답을 다 받지 못했어요', '답을 다 받지 못했어요만 남았어요'),
      '답을 다 받지 못했어요만 남았어요',
    );
    expect(
      SnoozeCard.bodyOf('연결이 불안정해요', '연결이 불안정해 질문을 보내지 못했어요.'),
      '연결이 불안정해 질문을 보내지 못했어요.',
    );
  });

  testWidgets('its buttons grow with larger text', (tester) async {
    Future<void> show() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [CardButton(label: '다시 시도', onPressed: () {})],
          ),
        ),
      ),
    );
    await show();
    expect(tester.getSize(find.byType(CardButton)).height, 48);

    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show();
    expect(drawnWhole(tester, find.text('다시 시도')), isTrue);
  });
}
