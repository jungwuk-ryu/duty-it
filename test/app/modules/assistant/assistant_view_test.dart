import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/views/assistant_view.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_chrome.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_composer.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Server implements AssistantBackend {
  final asked = <String>[];
  final askedIds = <String>[];
  final answers = <StreamController<AssistantStreamEvent>>[];
  final historyPages = Queue<RequestResult<AssistantHistoryPage>>();
  int historyReads = 0;

  AssistantStatus statusResult = const AssistantStatus(
    available: true,
    quota: AssistantQuota(limit: 20, used: 0, remaining: 20),
    suggestions: [
      AssistantSuggestion(label: '신규 간호사 공고', text: '서울 신규 간호사 공고 보여줘'),
      AssistantSuggestion(label: '수액 계산기', text: '수액 계산기 만들어줘'),
    ],
  );

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async => RequestSuccess(statusResult);

  @override
  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  }) async {
    historyReads++;
    return historyPages.isEmpty
        ? RequestSuccess(const AssistantHistoryPage(items: [], hasMore: false))
        : historyPages.removeFirst();
  }

  @override
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) {
    asked.add(text);
    askedIds.add(clientMessageId);
    final answer = StreamController<AssistantStreamEvent>();
    answers.add(answer);
    return answer.stream;
  }

  @override
  Stream<AssistantStreamEvent> follow(int turnId) => const Stream.empty();

  @override
  Future<RequestResult<bool>> cancel(int turnId) async => RequestSuccess(true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

const _quiz = WidgetPart({
  'v': 1,
  'id': 'w_quiz',
  'title': '기초 퀴즈',
  'root': {
    'type': 'quiz',
    'questions': [
      {
        'id': 'q1',
        'prompt': '정상 체온은 36.5도 안팎이다',
        'choices': [
          {'label': 'O', 'value': true},
          {'label': 'X', 'value': false},
        ],
        'answer': true,
        'explanation': '보통 36.5~37.5도 사이예요.',
      },
    ],
  },
}, '기초 퀴즈');

AssistantHistoryItem _item(int turnId, {DateTime? at}) => AssistantHistoryItem(
  turnId: turnId,
  clientMessageId: 'c-$turnId',
  userText: '질문 $turnId',
  status: 'COMPLETED',
  parts: [TextPart('답 $turnId')],
  createdAt: at ?? DateTime(2026, 12, 20, 9, turnId),
);

void main() {
  late _Server server;
  String? uid;

  setUp(() {
    Get.testMode = true;
    server = _Server();
    uid = 'nurse';
  });

  tearDown(() async {
    await Get.delete<AssistantService>(force: true);
    Get.reset();
  });

  Future<void> open(WidgetTester tester) async {
    Get.put(
      AssistantService(
        currentUid: () => uid,
        authChanges: const Stream.empty(),
        backend: server,
        applyEffect: (_) {},
        openLogin: () async {},
        openChat: (_) async {},
      ),
      permanent: true,
    );
    await tester.pumpWidget(const GetMaterialApp(home: AssistantView()));
    // The history comes in, the list settles, and the welcome arrives.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('a first visit welcomes with what to ask', (tester) async {
    await open(tester);

    expect(findText('무엇을 도와드릴까요?'), findsOneWidget);
    expect(findText('신규 간호사 공고'), findsOneWidget);
    expect(findText('수액 계산기'), findsOneWidget);
    expect(findText('오늘 20번 물어볼 수 있어요'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ChatHeader), matching: find.text('콩이')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the header counts down only once few are left', (tester) async {
    final header = find.byType(ChatHeader);
    AssistantStatus used(int count) => AssistantStatus(
      available: true,
      quota: AssistantQuota(limit: 30, used: count, remaining: 30 - count),
    );
    server.statusResult = used(1);
    await open(tester);
    Future<void> shows(int count, String line) async {
      Get.find<AssistantService>().status.value = used(count);
      await tester.pump(const Duration(milliseconds: 900));
      expect(
        find.descendant(of: header, matching: findText(line)),
        findsOneWidget,
      );
    }

    await shows(1, '채용과 행사, 공부를 물어봐요');
    await shows(24, '채용과 행사, 공부를 물어봐요');
    await shows(25, '오늘 5번 남았어요');
    await shows(29, '오늘 1번 남았어요');
    await shows(30, '오늘 질문을 모두 썼어요');
  });

  testWidgets('below the field stands what to keep in mind', (tester) async {
    await open(tester);
    final note = findText('AI 답은 틀릴 수 있어요 · 처방과 병원 지침이 먼저예요');
    expect(
      tester.getRect(note).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(ChatComposer)).bottom),
    );

    // Whatever is asked, and while it is answered.
    await tester.tap(findText('수액 계산기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(note, findsOneWidget);
  });

  testWidgets('it can be read over what lies behind it, keyboard or not', (
    tester,
  ) async {
    await open(tester);
    final fade = find.byWidgetPredicate(
      (widget) => switch (widget) {
        DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(:final colors)),
        ) =>
          colors.first.a == 0,
        _ => false,
      },
    );
    double coverBehindNote() {
      final note = tester.getRect(findText('AI 답은 틀릴 수 있어요 · 처방과 병원 지침이 먼저예요'));
      final box = tester.getRect(fade);
      final gradient =
          (tester.widget<DecoratedBox>(fade).decoration as BoxDecoration)
                  .gradient!
              as LinearGradient;
      final at = (note.top - box.top) / box.height;
      final stops = gradient.stops!;
      final next = stops.indexWhere((stop) => stop >= at);
      if (next < 0) return gradient.colors.last.a;
      final (from, to) = (stops[next - 1], stops[next]);
      return Color.lerp(
        gradient.colors[next - 1],
        gradient.colors[next],
        (at - from) / (to - from),
      )!.a;
    }

    expect(coverBehindNote(), greaterThan(.9));

    tester.view.viewInsets = FakeViewPadding(
      bottom: 336 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(coverBehindNote(), greaterThan(.9));
  });

  testWidgets('a suggestion left on its own takes the whole row', (
    tester,
  ) async {
    server.statusResult = const AssistantStatus(
      available: true,
      quota: AssistantQuota(limit: 20, used: 0, remaining: 20),
      suggestions: [
        AssistantSuggestion(label: '신규 간호사 공고', text: '서울 신규 간호사 공고 보여줘'),
        AssistantSuggestion(label: '수액 계산기', text: '수액 계산기 만들어줘'),
        AssistantSuggestion(label: '1월 학회 일정', text: '1월에 열리는 학회 알려줘'),
      ],
    );
    await open(tester);

    double width(String label) => tester
        .getSize(
          find
              .ancestor(of: findText(label), matching: find.byType(Expanded))
              .first,
        )
        .width;
    expect(width('1월 학회 일정'), greaterThan(width('수액 계산기') * 1.8));
  });

  testWidgets(
    'with the day\'s questions used, the field says when they return',
    (tester) async {
      final now = DateTime.now();
      server.statusResult = AssistantStatus(
        available: true,
        quota: AssistantQuota(
          limit: 20,
          used: 20,
          remaining: 0,
          resetsAt: DateTime(now.year, now.month, now.day + 1),
        ),
        suggestions: const [],
      );
      await open(tester);

      expect(findText('오늘 질문을 모두 썼어요'), findsOneWidget);
      expect(findText('자정에 다시 물어볼 수 있어요'), findsWidgets);
      // It still sends: the server knows best when the day turns.
      await tester.enterText(find.byType(TextField), '공고 알려줘');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('보내기'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(server.asked, ['공고 알려줘']);

      // The service waits for midnight to read the new day's questions.
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<AssistantService>(force: true);
    },
  );

  testWidgets('a suggestion asks its question', (tester) async {
    await open(tester);

    await tester.tap(findText('수액 계산기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(server.asked, ['수액 계산기 만들어줘']);
    expect(findText('수액 계산기 만들어줘'), findsOneWidget);
    expect(findText('무엇을 도와드릴까요?'), findsNothing);
  });

  testWidgets('assistive technology can press a suggestion', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);

    tester.semantics.tap(find.semantics.byLabel('수액 계산기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(server.asked, ['수액 계산기 만들어줘']);
    semantics.dispose();
  });

  testWidgets('the field sends what was typed and empties', (tester) async {
    await open(tester);

    await tester.enterText(find.byType(TextField), '  이번 주 행사 알려줘 ');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(server.asked, ['이번 주 행사 알려줘']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    // While the answer is written, the button stops it instead.
    expect(find.bySemanticsLabel('답 멈추기'), findsOneWidget);

    server.answers.single
      ..add(const TextDeltaEvent(0, '이번 주에는 세미나가 두 개 있어요.'))
      ..add(const DoneEvent(turnId: 3, status: 'COMPLETED'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.bySemanticsLabel('보내기'), findsOneWidget);
  });

  testWidgets('a question asked rests in full below the header', (
    tester,
  ) async {
    // Asked a moment ago, so no time shows above the new question.
    final now = DateTime.now();
    server.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [
            for (var id = 6; id >= 1; id--)
              _item(id, at: now.subtract(Duration(seconds: 60 - id))),
          ],
          hasMore: false,
        ),
      ),
    );
    await open(tester);

    await tester.enterText(find.byType(TextField), '중환자실 공고 알려줘');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final header = tester.getRect(find.byType(ChatHeader));
    final question = tester.getRect(findText('중환자실 공고 알려줘'));
    // Clear of the blur that fades out below the header.
    expect(question.top, greaterThan(header.bottom + 24));
  });

  testWidgets('a first question rests in full below the header', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(findText('수액 계산기'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final header = tester.getRect(find.byType(ChatHeader));
    final time = tester.getRect(find.byType(TimeDivider));
    expect(time.top, greaterThanOrEqualTo(header.bottom + 24));
    // Its time marks the start; nothing else sits under the header.
    expect(findText('여기서부터 대화가 이어져요'), findsNothing);
  });

  testWidgets('the way down shows once a row of the answer is out of sight', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(findText('수액 계산기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final down = find.bySemanticsLabel(RegExp('^맨 아래로'));

    // The answer grows a paragraph at a time until it runs past the field.
    for (var line = 0; line < 80; line++) {
      server.answers.single.add(
        TextDeltaEvent(0, '${line == 0 ? '' : '\n\n'}한 줄씩 늘어나는 답이에요.'),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final below = position.maxScrollExtent - position.pixels;
      if (below <= 64) {
        expect(down, findsNothing);
        continue;
      }
      // Just past the edge, not a screenful later.
      expect(below, lessThan(160));
      expect(down, findsOneWidget);
      server.answers.single.add(
        const DoneEvent(turnId: 3, status: 'COMPLETED'),
      );
      await tester.pump(const Duration(seconds: 1));
      return;
    }
    fail('The answer never ran past the field.');
  });

  testWidgets('a screen reader names each of an answer\'s buttons once', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(findText('수액 계산기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    server.answers.single
      ..add(
        SnapshotEvent(
          turnId: 3,
          clientMessageId: null,
          createdAt: DateTime.now(),
          status: 'RUNNING',
          statusText: null,
          parts: const {},
        ),
      )
      ..add(const TextDeltaEvent(0, '수액 계산기를 만들었어요.'))
      ..add(const DoneEvent(turnId: 3, status: 'COMPLETED'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    for (final name in ['답 복사', '좋아요', '별로예요']) {
      final button = tester.getSemantics(find.bySemanticsLabel(name));
      expect(button.tooltip, isEmpty, reason: name);
    }
  });

  testWidgets('what a quiz answer opens is brought up above the field', (
    tester,
  ) async {
    server.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [
            _item(1),
            AssistantHistoryItem(
              turnId: 2,
              clientMessageId: 'c-2',
              userText: '퀴즈 내줘',
              status: 'COMPLETED',
              parts: [const TextPart('한 문제 냈어요.'), _quiz],
              createdAt: DateTime(2026, 12, 20, 9, 2),
            ),
          ],
          hasMore: false,
        ),
      ),
    );
    await open(tester);

    await tester.tap(findText('○'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final field = tester.getRect(find.byType(ChatComposer));
    expect(tester.getRect(findText('결과 보기')).bottom, lessThan(field.top));

    await tester.tap(findText('결과 보기'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.getRect(findText('다시 풀기')).bottom, lessThan(field.top));
  });

  testWidgets('an answer still shows once the history numbers its parts anew', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(findText('신규 간호사 공고'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    // The stream gives a line break a part of its own; the history leaves
    // it out, so the parts after it move up by one there.
    server.answers.single
      ..add(
        SnapshotEvent(
          turnId: 3,
          clientMessageId: null,
          createdAt: DateTime.now(),
          status: 'RUNNING',
          statusText: null,
          parts: const {},
        ),
      )
      ..add(const TextDeltaEvent(0, '\n\n'))
      ..add(const PartEvent(1, _quiz))
      ..add(const TextDeltaEvent(2, '끝까지 풀어 보세요.'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(findText('기초 퀴즈'), findsOneWidget);

    server.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [
            AssistantHistoryItem(
              turnId: 3,
              clientMessageId: server.askedIds.single,
              userText: '서울 신규 간호사 공고 보여줘',
              status: 'COMPLETED',
              parts: const [_quiz, TextPart('끝까지 풀어 보세요.')],
            ),
          ],
          hasMore: false,
        ),
      ),
    );
    // Lost on the way, so the chat reads the history again.
    server.answers.single.add(
      const ErrorEvent(code: 'NOT_FOUND', message: '대화를 찾을 수 없습니다'),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(tester.takeException(), isNull);
    expect(server.historyPages, isEmpty, reason: 'the history was read');
    expect(findText('기초 퀴즈'), findsOneWidget);
    expect(findText('끝까지 풀어 보세요.'), findsOneWidget);
  });

  testWidgets('the conversation opens where it was left', (tester) async {
    server.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(items: [_item(1), _item(2)], hasMore: false),
      ),
    );
    await open(tester);

    expect(findText('질문 2'), findsOneWidget);
    expect(findText('무엇을 도와드릴까요?'), findsNothing);
    expect(findText('여기서부터 대화가 이어져요'), findsOneWidget);
  });

  testWidgets('a history that did not load can load again, and asking still '
      'works', (tester) async {
    server.historyPages
      ..add(RequestFail(null))
      ..add(RequestFail(null))
      ..add(RequestFail(null))
      ..add(
        RequestSuccess(AssistantHistoryPage(items: [_item(1)], hasMore: false)),
      );
    await open(tester);

    expect(findText('지난 대화를 불러오지 못했어요'), findsOneWidget);
    expect(findText('신규 간호사 공고'), findsOneWidget);

    server.historyPages
      ..clear()
      ..add(
        RequestSuccess(AssistantHistoryPage(items: [_item(1)], hasMore: false)),
      );
    await tester.tap(findText('다시 불러오기'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(findText('질문 1'), findsOneWidget);
    expect(findText('지난 대화를 불러오지 못했어요'), findsNothing);
  });

  testWidgets('that a history did not load is read across the screen in the '
      'largest text', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 780)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    server.historyPages
      ..add(RequestFail(null))
      ..add(RequestFail(null))
      ..add(RequestFail(null));
    await open(tester);

    expect(tester.takeException(), isNull);
    final text = findText('지난 대화를 불러오지 못했어요');
    expect(tester.getSize(text).width, greaterThan(200));
    expect(
      tester.getRect(findText('다시 불러오기')).top,
      greaterThan(tester.getRect(text).bottom),
    );
  });

  testWidgets('a guest is asked to sign in first', (tester) async {
    final semantics = tester.ensureSemantics();
    uid = null;
    await open(tester);

    expect(
      tester.getSemantics(find.bySemanticsLabel('로그인하고 물어보기')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
    expect(find.byType(TextField), findsNothing);
    expect(server.historyReads, 0);
  });

  testWidgets("a guest's way in grows with larger text", (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    uid = null;
    await open(tester);

    expect(drawnWhole(tester, find.text('로그인하고 물어보기')), isTrue);
  });

  testWidgets('a question over the limit is kept for editing', (tester) async {
    server.statusResult = const AssistantStatus(
      available: true,
      maxInputChars: 10,
    );
    await open(tester);

    await tester.enterText(find.byType(TextField), '열 글자를 훌쩍 넘는 아주 긴 질문');
    await tester.pump();

    // The field takes no more than the server does.
    final text = tester
        .widget<TextField>(find.byType(TextField))
        .controller!
        .text;
    expect(text.length, 10);
    expect(findText('10 / 10'), findsOneWidget);
  });
}
