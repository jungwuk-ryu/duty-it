import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

/// A server that is never reached in these tests.
class _NoBackend implements AssistantBackend {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

const _cards = WidgetPart({
  'v': 1,
  'id': 'w_picks',
  'root': {
    'type': 'entity_list',
    'items': [
      {'ref': 'volunteer:288'},
    ],
  },
  'entities': {
    'volunteer:288': {'title': '심폐소생술 교육'},
  },
}, '심폐소생술 교육');

/// The text shown in the answer, as it reads.
String _shown(WidgetTester tester) => [
  for (final rich in tester.widgetList<RichText>(find.byType(RichText)))
    rich.text.toPlainText().replaceAll('\u2060', ''),
].join('\n');

/// The link in the answer's text that reads [name], if there is one.
TextSpan? _link(WidgetTester tester, String name) {
  TextSpan? link;
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    rich.text.visitChildren((span) {
      if (span is TextSpan &&
          span.recognizer is TapGestureRecognizer &&
          span.text?.replaceAll('\u2060', '') == name) {
        link = span;
        return false;
      }
      return true;
    });
    if (link != null) break;
  }
  return link;
}

/// Taps [name] where the answer's text names an item.
void _tapName(WidgetTester tester, String name) {
  final link = _link(tester, name);
  expect(link, isNotNull, reason: '$name is not a link');
  (link!.recognizer! as TapGestureRecognizer).onTap!();
}

void main() {
  late AssistantChatController chat;
  late List<String> links;
  late List<String> asked;

  setUp(() {
    Get.testMode = true;
    chat = AssistantChatController(backend: _NoBackend());
    links = [];
    asked = [];
  });

  Future<void> pump(WidgetTester tester, ChatTurn turn) async {
    final handlers = TurnHandlers(
      chat: chat,
      ask: asked.add,
      toast: (message, {action, onAction, done = false}) {},
      openMemory: () {},
      signIn: () {},
      openTab: (_) {},
      buildWidget: (context, turn, slot, part) => const SizedBox.shrink(),
      openLink: links.add,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TurnView(turn: turn, handlers: handlers),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets("a question says when a patient's details were covered", (
    tester,
  ) async {
    ChatTurn turn(String text) => ChatTurn.fromHistory(
      AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: text,
        status: 'COMPLETED',
        parts: const [TextPart('답이에요.')],
      ),
    );
    const note = '환자 정보는 가리고 보냈어요';
    await pump(tester, turn('국시 ○× 퀴즈 내줘'));
    expect(find.text(note), findsNothing);
    // Whichever phone it was asked on.
    await pump(tester, turn('○○○호 김○○ 님 수액 속도 계산해줘'));
    expect(find.text(note), findsOneWidget);
    expect(
      tester.getRect(find.text(note)).top,
      greaterThan(tester.getRect(findTextContaining('수액')).bottom),
    );
  });

  testWidgets('an answer offers what to ask next once it has ended', (
    tester,
  ) async {
    const next = SuggestionsPart([
      AssistantSuggestion(label: '다음 긴 오프', text: '다음 긴 오프는 언제야?'),
    ]);
    ChatTurn turn(String status, List<TurnPart> parts) => ChatTurn.fromHistory(
      AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: '이번 달 나이트 며칠이야?',
        status: status,
        parts: parts,
      ),
    );
    const answer = TextPart('6번이에요.');

    await pump(tester, turn('RUNNING', const [answer, next]));
    expect(find.text('다음 긴 오프'), findsNothing);

    await pump(tester, turn('COMPLETED', const [answer, next]));
    final semantics = tester.ensureSemantics();
    expect(find.semantics.byLabel('이어서 물어보기'), findsOne);
    semantics.dispose();
    expect(
      tester.getTopLeft(find.text('다음 긴 오프')).dy,
      greaterThan(tester.getBottomLeft(find.byType(AnswerActions)).dy - 1),
    );
    await tester.tap(find.text('다음 긴 오프'));
    expect(asked, ['다음 긴 오프는 언제야?']);
  });

  testWidgets('an answer that waits on the user has no buttons of its own', (
    tester,
  ) async {
    const held = ConfirmPart(
      text: '근무표를 읽어도 될까요?',
      actions: [
        ConfirmAction(
          actionId: 'action-0001',
          label: '읽어도 돼요',
          style: 'primary',
        ),
      ],
      cancel: ConfirmAction(
        actionId: 'action-0002',
        label: '안 할래요',
        style: 'ghost',
      ),
    );
    await pump(
      tester,
      ChatTurn.fromHistory(
        const AssistantHistoryItem(
          turnId: 1,
          clientMessageId: 'c-1',
          userText: '이번 달 나이트 며칠이야?',
          status: 'COMPLETED',
          parts: [held],
        ),
      ),
    );
    expect(find.text('읽어도 돼요'), findsOneWidget);
    expect(find.byType(AnswerActions), findsNothing);
  });

  testWidgets('an answer names the items it shows by ref, and opens them', (
    tester,
  ) async {
    final turn = ChatTurn.fromHistory(
      const AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: '봉사 추천해 줘',
        status: 'COMPLETED',
        parts: [
          _cards,
          TextPart('**volunteer:288** — 기간이 길어요\n\n- job:3 도 있어요'),
        ],
      ),
    );
    await pump(tester, turn);

    final shown = _shown(tester);
    expect(shown, contains('심폐소생술 교육 — 기간이 길어요'));
    // Not shown by any widget here: named by what it is.
    expect(shown, contains('채용 공고 도 있어요'));
    expect(shown, isNot(contains('volunteer:288')));
    expect(shown, isNot(contains('job:3')));

    _tapName(tester, '심폐소생술 교육');
    _tapName(tester, '채용 공고');
    expect(links, ['volunteer:288', 'job:3']);
  });

  testWidgets('links in an answer are in 듀잇 red, not the app link blue', (
    tester,
  ) async {
    final turn = ChatTurn.fromHistory(
      const AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: '봉사 추천해 줘',
        status: 'COMPLETED',
        parts: [
          _cards,
          TextPart('volunteer:288 은 [듀잇](https://dutyit.net/volunteer) 에도 있어요'),
        ],
      ),
    );
    await pump(tester, turn);

    final colors = AssistantColors.of(tester.element(find.byType(TurnView)));
    expect(colors.accentInk, isNot(colors.palette.link));
    // An item the text names, and a page of 듀잇's.
    for (final name in ['심폐소생술 교육', '듀잇']) {
      expect(_link(tester, name)?.style?.color, colors.accentInk, reason: name);
    }
  });

  testWidgets('a copied answer names its items too', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final turn = ChatTurn.fromHistory(
      const AssistantHistoryItem(
        turnId: 1,
        clientMessageId: 'c-1',
        userText: '봉사 추천해 줘',
        status: 'COMPLETED',
        parts: [_cards, TextPart('**volunteer:288** 를 추천해요')],
      ),
    );
    await pump(tester, turn);

    await tester.tap(find.bySemanticsLabel('답 복사'));
    await tester.pump(const Duration(seconds: 3));
    expect(copied, contains('**심폐소생술 교육** 를 추천해요'));
    expect(copied, isNot(contains('volunteer:288')));
  });

  testWidgets('text that names an item before its widget comes is renamed', (
    tester,
  ) async {
    final turn = ChatTurn(clientMessageId: 'c-1', userText: '봉사 추천해 줘');
    turn.applySnapshot(
      turnId: 1,
      createdAt: null,
      statusText: null,
      parts: const {0: TextPart('**volunteer:288** 를 추천해요\n\n이유는')},
    );
    await pump(tester, turn);
    expect(_shown(tester), contains('봉사 활동 를 추천해요'));

    turn.applySnapshot(
      turnId: 1,
      createdAt: null,
      statusText: null,
      parts: const {0: TextPart('**volunteer:288** 를 추천해요\n\n이유는'), 1: _cards},
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_shown(tester), contains('심폐소생술 교육 를 추천해요'));
  });

  testWidgets('a ref never shows while the answer flows in', (tester) async {
    final turn = ChatTurn(
      clientMessageId: 'c-1',
      userText: '봉사 추천해 줘',
      live: true,
    );
    const pieces = [
      '추천은 **volun',
      '추천은 **volunteer:2',
      '추천은 **volunteer:288',
      '추천은 **volunteer:288** 이에요. 기간이 길어서 좋아요.',
    ];
    final seen = <String>[];
    for (final (index, text) in pieces.indexed) {
      turn.applySnapshot(
        turnId: 1,
        createdAt: null,
        statusText: null,
        // The text after the cards is the part still being written.
        parts: {0: _cards, 1: TextPart(text)},
      );
      if (index == 0) {
        await pump(tester, turn);
      }
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(_shown(tester));
      }
    }
    await tester.pump(const Duration(seconds: 2));
    seen.add(_shown(tester));

    expect(seen.where((text) => text.contains('volun')), isEmpty);
    expect(seen.where((text) => text.contains(':2')), isEmpty);
    expect(seen.last, contains('추천은 심폐소생술 교육 이에요.'));
    expect(findTextContaining('volunteer', findRichText: true), findsNothing);
  });

  testWidgets('small buttons wrap where larger text does not fit', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Column(
            children: [
              MemoryChip(onTap: () {}),
              PillButton(label: '공고·행사가 실제와 달라요', onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a line between days wraps its date in larger text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> height(double scale) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Column(
              children: [TimeDivider(time: DateTime(2025, 12, 25, 23, 59))],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return tester.getSize(find.text('2025년 12월 25일 오후 11:59')).height;
    }

    final line = await height(1);
    expect(await height(3), greaterThan(line * 3));
  });

  testWidgets('a notice is read across the screen in the largest text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 780)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    Future<void> show(double scale) => tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: NoticeView(
            notice: const NoticePart(
              level: 'error',
              code: 'ASSISTANT_FAILED',
              text: '답을 끝까지 만들지 못했어요.',
            ),
            question: '질문',
            onAsk: asked.add,
          ),
        ),
      ),
    );
    final text = find.text('답을 끝까지 만들지 못했어요.');
    final button = find.text('다시 물어보기');

    await show(1);
    expect(tester.getCenter(button).dy, tester.getCenter(text).dy);

    await show(3);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(text).width, greaterThan(200));
    expect(
      tester.getRect(button).top,
      greaterThan(tester.getRect(text).bottom),
    );
    await tester.tap(button);
    expect(asked, ['질문']);
  });
}
