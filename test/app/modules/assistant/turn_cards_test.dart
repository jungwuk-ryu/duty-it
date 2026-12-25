import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/shown_text.dart';

void main() {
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
