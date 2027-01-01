import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_stream_client.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_live_event.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// A stream the test writes to, one per call to the server.
class _Call {
  _Call(this.kind, {this.clientMessageId, this.turnId, this.text});

  final String kind;
  final String? clientMessageId;
  final int? turnId;
  final String? text;
  final controller = StreamController<AssistantStreamEvent>();

  void add(AssistantStreamEvent event) => controller.add(event);
  void drop() => controller.close();
  void fail(Object error) => controller
    ..addError(error)
    ..close();
}

class _FakeBackend implements AssistantBackend {
  final calls = <_Call>[];
  final cancelled = <int>[];
  final rated = <(int, String?)>[];
  final ran = <String>[];
  final historyPages = Queue<RequestResult<AssistantHistoryPage>>();
  int historyReads = 0;
  final historyBefore = <int?>[];
  final saved = <(int, String, Map<String, Object?>, String?)>[];
  final saveResults = Queue<RequestResult<int>>();
  final live = <StreamController<AssistantLiveEvent>>[];
  bool liveRefused = false;
  RequestResult<bool> cancelResult = RequestSuccess(true);
  RequestResult<bool> rateResult = RequestSuccess(true);

  /// Answers the next rating once completed.
  Completer<RequestResult<bool>>? heldRate;

  /// Answers the next button once completed.
  Completer<RequestResult<AssistantActionResult>>? heldAction;
  RequestResult<bool> clearResult = RequestSuccess(true);
  int clears = 0;
  Completer<RequestResult<AssistantHistoryPage>>? _heldHistory;

  /// Keeps the next page of the history back until this completes.
  Completer<RequestResult<AssistantHistoryPage>> holdHistory() =>
      _heldHistory = Completer();

  RequestResult<AssistantActionResult> actionResult = RequestSuccess(
    const AssistantActionResult(
      actionId: 'action-0001',
      done: true,
      message: '북마크를 해제했어요',
      alreadyHandled: false,
    ),
  );

  _Call get last => calls.last;

  @override
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) {
    final call = _Call('ask', clientMessageId: clientMessageId, text: text);
    calls.add(call);
    return call.controller.stream;
  }

  @override
  Stream<AssistantStreamEvent> follow(int turnId) {
    final call = _Call('follow', turnId: turnId);
    calls.add(call);
    return call.controller.stream;
  }

  @override
  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  }) async {
    historyReads++;
    historyBefore.add(before);
    final held = _heldHistory;
    _heldHistory = null;
    if (held != null) return held.future;
    return historyPages.isEmpty
        ? RequestSuccess(const AssistantHistoryPage(items: [], hasMore: false))
        : historyPages.removeFirst();
  }

  @override
  Future<RequestResult<int>> saveWidgetInputs(
    int turnId,
    String widgetId, {
    required Map<String, Object?> inputs,
    String? deviceId,
  }) async {
    saved.add((turnId, widgetId, inputs, deviceId));
    return saveResults.isEmpty
        ? RequestSuccess(saved.length)
        : saveResults.removeFirst();
  }

  @override
  Stream<AssistantLiveEvent> events() {
    if (liveRefused) throw UnimplementedError();
    final controller = StreamController<AssistantLiveEvent>();
    live.add(controller);
    return controller.stream;
  }

  @override
  Future<RequestResult<bool>> cancel(int turnId) async {
    cancelled.add(turnId);
    return cancelResult;
  }

  @override
  Future<RequestResult<bool>> rate(
    int turnId, {
    required String? feedback,
    String? reason,
  }) async {
    rated.add((turnId, feedback));
    final held = heldRate;
    heldRate = null;
    return held?.future ?? rateResult;
  }

  @override
  Future<RequestResult<AssistantActionResult>> runAction(
    String actionId,
  ) async {
    ran.add(actionId);
    final held = heldAction;
    heldAction = null;
    return held?.future ?? actionResult;
  }

  @override
  Future<RequestResult<bool>> clearHistory() async {
    clears++;
    return clearResult;
  }

  @override
  Future<RequestResult<bool>> setDutyAccess(bool allowed) =>
      throw UnimplementedError();

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) => throw UnimplementedError();

  @override
  Future<RequestResult<AssistantMemories>> memories() =>
      throw UnimplementedError();

  @override
  Future<RequestResult<AssistantMemory>> addMemory({
    required String category,
    required String content,
  }) => throw UnimplementedError();

  @override
  Future<RequestResult<AssistantMemory>> updateMemory(
    int memoryId, {
    String? category,
    String? content,
  }) => throw UnimplementedError();

  @override
  Future<RequestResult<bool>> deleteMemory(int memoryId) =>
      throw UnimplementedError();

  @override
  Future<RequestResult<bool>> deleteAllMemories() => throw UnimplementedError();

  @override
  Future<RequestResult<bool>> setMemoryEnabled(bool enabled) =>
      throw UnimplementedError();
}

SnapshotEvent _snapshot(int turnId, [Map<int, TurnPart> parts = const {}]) =>
    SnapshotEvent(
      turnId: turnId,
      clientMessageId: null,
      createdAt: null,
      status: 'RUNNING',
      statusText: '생각하고 있어요',
      parts: parts,
    );

AssistantHistoryItem _item(int turnId, {String status = 'COMPLETED'}) =>
    AssistantHistoryItem(
      turnId: turnId,
      clientMessageId: 'c-$turnId',
      userText: '질문 $turnId',
      status: status,
      parts: [TextPart('답 $turnId')],
    );

/// The card an answer ends with when it waits on the user's leave.
const _asking = ConfirmPart(
  text: '근무표를 읽어도 될까요?\n내 근무 종류와 시간만 읽어요.',
  actions: [
    ConfirmAction(label: '읽어도 돼요', actionId: 'yes-0001', style: 'primary'),
  ],
  cancel: ConfirmAction(label: '안 할래요', actionId: 'no-0001', style: 'danger'),
);

/// A turn whose answer waits, as the history has it.
AssistantHistoryItem _waiting(int turnId) => AssistantHistoryItem(
  turnId: turnId,
  clientMessageId: 'c-$turnId',
  userText: '이번 달 나이트 몇 번이야?',
  status: 'COMPLETED',
  parts: const [_asking],
  screen: 'CALENDAR',
);

AssistantHistoryPage _page(
  List<AssistantHistoryItem> items, {
  bool hasMore = false,
}) => AssistantHistoryPage(
  items: items,
  hasMore: hasMore,
  nextBefore: hasMore ? items.first.turnId : null,
);

RequestResult<AssistantActionResult> _answered(
  String message, {
  bool done = true,
  bool resends = false,
}) => RequestSuccess(
  AssistantActionResult(
    actionId: 'any',
    done: done,
    message: message,
    alreadyHandled: false,
    resendsQuestion: resends,
  ),
);

const _calculator = {
  'v': 1,
  'id': 'w_calc',
  'title': '수액 계산기',
  'state': {'volume': 1000, 'hours': 8},
  'root': {
    'type': 'column',
    'children': [
      {'type': 'number_input', 'label': '총 수액량', 'bind': 'volume'},
      {'type': 'number_input', 'label': '주입 시간', 'bind': 'hours'},
    ],
  },
};

/// A turn whose answer is the calculator, as the history has it.
AssistantHistoryItem _calculatorTurn(
  int turnId, {
  Map<String, AssistantWidgetInputs> inputs = const {},
}) => AssistantHistoryItem(
  turnId: turnId,
  clientMessageId: 'c-$turnId',
  userText: '수액 계산기',
  status: 'COMPLETED',
  parts: const [WidgetPart(_calculator, '수액 계산기')],
  widgetInputs: inputs,
);

/// The calculator of [turn] as its widget would draw it.
WidgetRuntime _draw(AssistantChatController chat, ChatTurn turn) {
  final runtime = WidgetRuntime(WidgetDocument.read(_calculator)!);
  final saved = turn.widgetInputs['w_calc'];
  if (saved != null) runtime.importInputs(saved.inputs);
  runtime.onEdit = () => chat.widgetEdited(turn, runtime);
  turn.partState[0] = runtime;
  return runtime;
}

AssistantWidgetInputs _volume(num volume, int revision) =>
    AssistantWidgetInputs(
      inputs: {
        'state': {'volume': volume, 'hours': 8},
      },
      revision: revision,
    );

Future<void> _wait([int milliseconds = 40]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeBackend backend;
  late AssistantChatController chat;
  late List<AssistantQuota> quotas;
  late List<AssistantEffect> effects;
  late List<ChatSignal> signals;
  late int usedUp;
  AssistantStatus? status;

  setUp(() {
    Get.testMode = true;
    backend = _FakeBackend();
    quotas = [];
    effects = [];
    signals = [];
    usedUp = 0;
    status = null;
    chat = AssistantChatController(
      backend: backend,
      refreshStatus: ({bool force = false}) async => status,
      onQuota: quotas.add,
      onUsedUp: () => usedUp++,
      onEffect: effects.add,
      retryDelays: const [Duration.zero, Duration.zero],
      unavailableRetryDelays: const [Duration.zero, Duration.zero],
      stopTimeout: const Duration(milliseconds: 50),
      widgetSaveDelay: const Duration(milliseconds: 10),
      liveRetryDelays: const [Duration(milliseconds: 10)],
    );
    chat.onStart();
    chat.signals.listen(signals.add);
  });

  tearDown(() => chat.onDelete());

  test('an answer streams into its turn and ends', () async {
    expect(chat.send('  서울 공고  ', screen: 'JOBS'), isTrue);
    final turn = chat.recent.single;
    expect(turn.userText, '서울 공고');
    expect(chat.pinned.value, turn);
    await _settle();
    expect(signals.single, isA<AskedSignal>());
    expect(turn.activity, '생각하고 있어요');

    backend.last.add(_snapshot(7));
    backend.last.add(const StatusEvent('채용 공고를 찾고 있어요'));
    await _settle();
    expect(turn.turnId, 7);
    expect(turn.activity, '채용 공고를 찾고 있어요');

    backend.last.add(const TextDeltaEvent(0, '찾았어요'));
    backend.last.add(const TextDeltaEvent(0, '!'));
    await _settle();
    expect(turn.activity, isNull, reason: 'text is coming');
    expect((turn.partAt(0)! as TextPart).text, '찾았어요!');
    expect(turn.growingSlot, 0);

    backend.last.add(
      const DoneEvent(
        turnId: 7,
        status: 'COMPLETED',
        quota: AssistantQuota(limit: 30, used: 1, remaining: 29),
      ),
    );
    await _settle();
    expect(turn.phase, TurnPhase.finished);
    expect(turn.canRate, isTrue);
    expect(chat.active.value, isNull);
    expect(quotas.single.remaining, 29);
  });

  test('a dropped answer is joined again from its snapshot', () async {
    chat.send('질문');
    final turn = chat.recent.single;
    backend.last.add(_snapshot(9));
    backend.last.add(const TextDeltaEvent(0, '앞부분'));
    await _settle();
    backend.last.drop();
    await _settle();

    expect(backend.last.kind, 'follow');
    expect(backend.last.turnId, 9);
    backend.last.add(_snapshot(9, {0: const TextPart('앞부분 뒷부분')}));
    backend.last.add(const DoneEvent(turnId: 9, status: 'COMPLETED'));
    await _settle();
    expect((turn.partAt(0)! as TextPart).text, '앞부분 뒷부분');
    expect(turn.phase, TurnPhase.finished);
  });

  test('a question lost on the way is sent again under its id', () async {
    chat.send('질문');
    final first = backend.last;
    first.fail(const AssistantStreamException(AssistantStreamFailure.network));
    await _settle();
    expect(backend.calls, hasLength(2));
    expect(backend.last.kind, 'ask');
    expect(backend.last.clientMessageId, first.clientMessageId);
  });

  test('after the retries run out, the turn offers to try again', () async {
    chat.send('질문');
    for (var i = 0; i < 3; i++) {
      backend.last.fail(
        const AssistantStreamException(AssistantStreamFailure.network),
      );
      await _settle();
    }
    final turn = chat.recent.single;
    expect(turn.phase, TurnPhase.failed);
    expect(turn.error?.code, TurnError.network);
    expect(chat.busy, isFalse);

    final asked = backend.calls.length;
    chat.retry(turn);
    expect(backend.calls, hasLength(asked + 1));
    expect(backend.last.clientMessageId, turn.clientMessageId);
  });

  test('a busy server hands the question back and the running answer is '
      'followed', () async {
    status = const AssistantStatus(available: true, runningTurnId: 4);
    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [_item(4, status: 'RUNNING')],
          hasMore: false,
        ),
      ),
    );
    chat.send('두 번째 질문');
    backend.last.add(
      const ErrorEvent(code: 'ASSISTANT_BUSY', message: '앞의 질문에 아직 답하고 있어요.'),
    );
    await _settle();
    expect(chat.composer.text, '두 번째 질문');
    expect(signals.whereType<ToastSignal>().single.message, contains('앞의 질문'));
    expect(chat.recent.map((t) => t.turnId), [4]);
    expect(backend.last.kind, 'follow');
    expect(backend.last.turnId, 4);
  });

  test('a refused question keeps what was typed since', () async {
    chat.send('야간 전담 공고 찾아줘');
    chat.composer.text = '서울만요';
    backend.last.add(
      const ErrorEvent(code: 'INVALID_REQUEST', message: '질문을 보낼 수 없어요.'),
    );
    await _settle();

    expect(chat.recent, isEmpty);
    expect(chat.composer.text, '야간 전담 공고 찾아줘\n서울만요');
    expect(chat.composer.selection.baseOffset, chat.composer.text.length);
  });

  test("a patient's details stay on this phone", () async {
    await chat.opened();
    chat.send(' 702호 김가나 님 수액 1000ml 속도 계산해줘 ');
    await _settle();
    const covered = '○○○호 김○○ 님 수액 1000ml 속도 계산해줘';
    expect(backend.last.text, covered);
    expect(chat.recent.single.userText, covered);
  });

  group('an answer no server can hand over', () {
    // What a server sends for an answer that another one was writing: an
    // empty snapshot, as it has nothing of it, and then that it cannot help.
    void refuse() => backend.last
      ..add(_snapshot(30))
      ..add(
        const ErrorEvent(
          code: 'ASSISTANT_TURN_UNAVAILABLE',
          message: '답을 이어서 받을 수 없어요.',
        ),
      );

    test('keeps what it showed and ends after a few tries', () async {
      chat.send('질문');
      final turn = chat.recent.single;
      backend.last.add(_snapshot(30));
      backend.last.add(const TextDeltaEvent(0, '앞부분'));
      await _settle();
      // The server writing it went away.
      backend.last.drop();
      await _settle();

      for (var round = 0; round < 3; round++) {
        expect(backend.last.kind, 'follow', reason: 'round $round');
        refuse();
        await _settle();
        expect(
          (turn.partAt(0)! as TextPart).text,
          '앞부분',
          reason: 'round $round',
        );
      }
      await _settle();
      expect(backend.calls, hasLength(4), reason: 'one ask, three follows');
      expect(turn.phase, TurnPhase.failed);
      expect(turn.error?.code, 'ASSISTANT_TURN_UNAVAILABLE');
      expect(chat.busy, isFalse);
      expect(chat.send('다른 질문'), isTrue);
    });

    test('is not followed again while the server still says it runs', () async {
      AssistantHistoryPage page() => AssistantHistoryPage(
        items: [_item(30, status: 'RUNNING')],
        hasMore: false,
      );
      backend.historyPages.add(RequestSuccess(page()));
      await chat.ensureLoaded();
      final turn = chat.recent.single;
      // The history read again once the tries run out says the same.
      backend.historyPages.add(RequestSuccess(page()));

      for (var round = 0; round < 3; round++) {
        expect(backend.last.kind, 'follow', reason: 'round $round');
        refuse();
        await _settle();
      }
      await _settle();
      expect(backend.historyPages, isEmpty, reason: 'the history was read');
      expect(backend.calls, hasLength(3));
      expect(turn.phase, TurnPhase.failed);
      expect((turn.partAt(0)! as TextPart).text, '답 30');

      // The server still holds it, so a new question is turned away.
      status = const AssistantStatus(available: true, runningTurnId: 30);
      chat.send('다시 물어볼게요');
      backend.last.add(
        const ErrorEvent(code: 'ASSISTANT_BUSY', message: '앞의 질문에 아직 답하고 있어요.'),
      );
      await _settle();
      expect(chat.composer.text, '다시 물어볼게요');
      expect(backend.calls, hasLength(4), reason: 'only the question');
      expect(turn.phase, TurnPhase.failed);
    });

    test('an empty snapshot still clears an answer that ended so', () async {
      chat.send('질문');
      final turn = chat.recent.single;
      backend.last.add(_snapshot(30));
      backend.last.add(const TextDeltaEvent(0, '막힌 글'));
      await _settle();
      backend.last.drop();
      await _settle();
      // The answer ended elsewhere with nothing kept, as when the check
      // after it took the text back.
      backend.last
        ..add(_snapshot(30))
        ..add(const DoneEvent(turnId: 30, status: 'FAILED'));
      await _settle();
      expect(turn.partAt(0), isNull);
      expect(turn.phase, TurnPhase.finished);
    });
  });

  group('a question the day has no room for', () {
    Future<ChatTurn> ask() async {
      chat.send('질문');
      backend.last.add(
        const ErrorEvent(code: 'ASSISTANT_DAILY_LIMIT', message: '오늘은 다 썼어요'),
      );
      await _settle();
      return chat.recent.single;
    }

    test('is asked under a new id once there is room', () async {
      final turn = await ask();
      final first = backend.last.clientMessageId;
      expect(turn.error?.isDailyLimit, isTrue);
      expect(usedUp, 1);
      // Trying again at once is of no use.
      expect(turn.error?.canRetry, isFalse);
      chat.retry(turn);
      expect(backend.calls, hasLength(2));
      expect(backend.last.kind, 'ask');
      expect(backend.last.clientMessageId, isNot(first));
    });

    test('goes back to where it was typed', () async {
      final turn = await ask();
      chat.composer.text = '그리고';
      chat.takeBack(turn);
      await _settle();
      expect(chat.recent, isEmpty);
      expect(chat.pinned.value, isNull);
      expect(chat.composer.text, '질문\n그리고');
      expect(
        signals.whereType<ToastSignal>().single.message,
        '질문은 입력칸에 적어 뒀어요',
      );
      expect(backend.calls, hasLength(1));
    });

    test('one that is answered stays', () async {
      chat.send('질문');
      final turn = chat.recent.single;
      chat.takeBack(turn);
      expect(chat.recent, [turn]);
      expect(chat.composer.text, isEmpty);
    });
  });

  test('a refused question is asked anew under a new id', () async {
    chat.send('질문');
    final first = backend.last.clientMessageId;
    backend.last.add(
      const ErrorEvent(
        code: 'ASSISTANT_OVERLOADED',
        message: '몰려요',
        retryAfterSeconds: 10,
      ),
    );
    await _settle();
    final turn = chat.recent.single;
    expect(turn.notCounted, isTrue);
    expect(turn.error?.retryAfterSeconds, 10);
    chat.retry(turn);
    expect(backend.last.kind, 'ask');
    expect(backend.last.clientMessageId, isNot(first));
  });

  test(
    'stopping before the server names the turn stops it once it does',
    () async {
      chat.send('질문');
      chat.stop();
      final turn = chat.recent.single;
      expect(turn.activity, '멈추고 있어요');
      backend.last.add(_snapshot(12));
      await _settle();
      expect(backend.cancelled, [12]);
      backend.last.add(const DoneEvent(turnId: 12, status: 'CANCELLED'));
      await _settle();
      expect(turn.stopped, isTrue);
      expect(turn.notCounted, isTrue);
    },
  );

  test(
    'an answer stopped before the server named it is stopped there too',
    () async {
      chat.send('질문');
      final turn = chat.recent.single;
      final id = backend.last.clientMessageId!;
      AssistantHistoryPage page(String status, List<TurnPart> parts) =>
          AssistantHistoryPage(
            items: [
              AssistantHistoryItem(
                turnId: 40,
                clientMessageId: id,
                userText: '질문',
                status: status,
                parts: parts,
              ),
            ],
            hasMore: false,
          );
      // The server took the question, but nothing of it got here.
      backend.historyPages.add(RequestSuccess(page('RUNNING', const [])));
      chat.stop();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await _settle();
      expect(turn.stopped, isTrue);
      expect(backend.cancelled, [40]);
      expect(chat.busy, isFalse);

      // Once it ended there, what it kept shows.
      backend.historyPages.add(
        RequestSuccess(page('CANCELLED', const [TextPart('앞부분')])),
      );
      await chat.ensureLoaded(refresh: true);
      expect(turn.turnId, 40);
      expect(turn.stopped, isTrue);
      expect((turn.partAt(0)! as TextPart).text, '앞부분');
    },
  );

  test('an answer that never says it stopped is stopped here', () async {
    chat.send('질문');
    backend.last.add(_snapshot(13));
    backend.last.add(const TextDeltaEvent(0, '일부'));
    await _settle();
    chat.stop();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final turn = chat.recent.single;
    expect(turn.stopped, isTrue);
    expect(turn.notCounted, isFalse, reason: 'it showed something');
  });

  test('a failed stop says so and keeps the answer coming', () async {
    backend.cancelResult = RequestFail(null);
    chat.send('질문');
    backend.last.add(_snapshot(14));
    await _settle();
    chat.stop();
    await _settle();
    final turn = chat.recent.single;
    expect(turn.stopRequested, isFalse);
    expect(turn.running, isTrue);
    expect(
      signals.whereType<ToastSignal>().single.message,
      contains('멈추지 못했어요'),
    );
  });

  test('the history joins an answer still being written', () async {
    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [
            _item(1),
            _item(2, status: 'RUNNING'),
          ],
          hasMore: true,
          nextBefore: 1,
        ),
      ),
    );
    await chat.ensureLoaded();
    expect(chat.historyState.value, HistoryState.ready);
    expect(chat.recent.map((t) => t.turnId), [1, 2]);
    expect(backend.last.kind, 'follow');
    expect(backend.last.turnId, 2);

    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(items: [_item(-1), _item(0)], hasMore: false),
      ),
    );
    await chat.loadOlder();
    expect(chat.older.map((t) => t.turnId), [0, -1], reason: 'newest first');
    expect(chat.olderState.value, HistoryState.end);
  });

  test('a history that catches up keeps the turns scrolled up to', () async {
    backend.historyPages
      ..add(
        RequestSuccess(
          AssistantHistoryPage(
            items: [_item(3), _item(4)],
            hasMore: true,
            nextBefore: 3,
          ),
        ),
      )
      ..add(
        RequestSuccess(
          AssistantHistoryPage(items: [_item(1), _item(2)], hasMore: false),
        ),
      );
    await chat.ensureLoaded();
    await chat.loadOlder();
    expect(chat.turns.map((t) => t.turnId), [1, 2, 3, 4]);
    final shown = chat.turns.toList();

    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [_item(4), _item(5)],
          hasMore: true,
          nextBefore: 4,
        ),
      ),
    );
    await chat.ensureLoaded(refresh: true);
    expect(chat.turns.map((t) => t.turnId), [1, 2, 3, 4, 5]);
    expect(chat.turns.take(4), shown, reason: 'the same turns, as they were');
    expect(chat.olderState.value, HistoryState.end);

    // A page that does not reach what is shown takes its place.
    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [_item(30), _item(31)],
          hasMore: true,
          nextBefore: 30,
        ),
      ),
    );
    await chat.ensureLoaded(refresh: true);
    expect(chat.turns.map((t) => t.turnId), [30, 31]);
    expect(chat.olderState.value, HistoryState.idle);
    backend.historyPages.add(
      RequestSuccess(AssistantHistoryPage(items: [_item(29)], hasMore: false)),
    );
    await chat.loadOlder();
    expect(backend.historyBefore.last, 30);
  });

  test('the first page loads more from before itself, though a question '
      'asked meanwhile is in it', () async {
    chat.send('질문');
    backend.last.add(_snapshot(2));
    await _settle();
    final asked = chat.recent.single;
    backend.historyPages.add(
      RequestSuccess(
        AssistantHistoryPage(
          items: [
            _item(1),
            AssistantHistoryItem(
              turnId: 2,
              clientMessageId: asked.clientMessageId,
              userText: '질문',
              status: 'RUNNING',
              parts: const [],
            ),
          ],
          hasMore: true,
          nextBefore: 1,
        ),
      ),
    );
    await chat.ensureLoaded(refresh: true);
    expect(chat.recent.map((t) => t.turnId), [1, 2]);
    expect(chat.recent.last, asked);
    expect(chat.olderState.value, HistoryState.idle);
    await chat.loadOlder();
    expect(backend.historyBefore.last, 1);
  });

  test('a history that fails to load still lets questions through', () async {
    backend.historyPages.add(RequestFail(null));
    await chat.ensureLoaded();
    expect(chat.historyState.value, HistoryState.failed);
    expect(chat.send('질문'), isTrue);
  });

  test('a rating that fails is taken back', () async {
    chat.send('질문');
    backend.last.add(_snapshot(20, {0: const TextPart('답')}));
    backend.last.add(const DoneEvent(turnId: 20, status: 'COMPLETED'));
    await _settle();
    final turn = chat.recent.single;
    backend.rateResult = RequestFail(null);
    await chat.rate(turn, 'UP');
    expect(turn.feedback, isNull);
    backend.rateResult = RequestSuccess(true);
    await chat.rate(turn, 'DOWN', reason: '틀렸어요');
    expect(turn.feedback, 'DOWN');
    expect(backend.rated.last, (20, 'DOWN'));
  });

  test('a history read before a rating does not take it back', () async {
    const answered = AssistantHistoryItem(
      turnId: 20,
      clientMessageId: 'c-20',
      userText: '질문',
      status: 'COMPLETED',
      parts: [TextPart('답')],
    );
    RequestResult<AssistantHistoryPage> page(AssistantHistoryItem item) =>
        RequestSuccess(AssistantHistoryPage(items: [item], hasMore: false));
    backend.historyPages.add(page(answered));
    await chat.ensureLoaded();
    final turn = chat.recent.single;

    // Rated while the page is on its way.
    var held = backend.holdHistory();
    var loading = chat.ensureLoaded(refresh: true);
    await chat.rate(turn, 'UP');
    held.complete(page(answered));
    await loading;
    expect(turn.feedback, 'UP');

    // The page is on its way while the rating is.
    final rating = Completer<RequestResult<bool>>();
    backend.heldRate = rating;
    unawaited(chat.rate(turn, 'DOWN'));
    held = backend.holdHistory();
    loading = chat.ensureLoaded(refresh: true);
    rating.complete(RequestSuccess(true));
    await _settle();
    held.complete(page(answered));
    await loading;
    expect(turn.feedback, 'DOWN');

    // One read since then says how it is now, as rated on another phone.
    backend.historyPages.add(page(answered));
    await chat.ensureLoaded(refresh: true);
    expect(turn.feedback, isNull);
  });

  test('a button runs once and the app hears what changed', () async {
    await chat.runAction('action-0001');
    await chat.runAction('action-0001');
    expect(backend.ran, ['action-0001']);
    expect(chat.actions['action-0001']?.status, ActionStatus.done);
    expect(effects.single.bookmarks, isTrue);
  });

  test('a second question waits for the first answer', () async {
    chat.send('첫 질문');
    expect(chat.send('둘째 질문'), isFalse);
    expect(chat.recent, hasLength(1));
    await _settle();
    expect(signals.whereType<ToastSignal>(), isNotEmpty);
  });

  group('an answer that waits on the user', () {
    late ChatTurn turn;

    ConfirmAction yes() => _asking.actions.single;
    ConfirmAction no() => _asking.cancel!;
    Future<void> press(ConfirmAction action) => chat.settle(turn, 0, action);
    ActionState? stateOf(ConfirmAction action) => chat.actions[action.actionId];
    String textOf(ChatTurn turn) => (turn.partAt(0)! as TextPart).text;

    /// The turn as the server keeps it.
    AssistantHistoryItem kept() => AssistantHistoryItem(
      turnId: 7,
      clientMessageId: turn.clientMessageId,
      userText: turn.userText,
      status: 'COMPLETED',
      parts: const [_asking],
    );

    /// Asks, and has the answer end with the card.
    Future<void> ask() async {
      chat.send('이번 달 나이트 몇 번이야?', screen: 'CALENDAR');
      turn = chat.recent.single;
      backend.last
        ..add(_snapshot(7))
        ..add(const PartEvent(0, _asking));
      await _settle();
      expect(turn.waiting, isFalse, reason: 'the server is not there yet');
      backend.last.add(const DoneEvent(turnId: 7, status: 'COMPLETED'));
      await _settle();
      expect(turn.waiting, isTrue);
      expect(turn.canRate, isFalse, reason: 'nothing is answered yet');
      backend.actionResult = _answered('이제 읽을 수 있어요', resends: true);
    }

    test('goes on in its place after a yes', () async {
      await ask();
      final first = backend.last;
      signals.clear();
      await press(yes());
      expect(backend.ran, ['yes-0001']);
      expect(backend.last, isNot(first));
      expect(backend.last.kind, 'ask');
      expect(backend.last.clientMessageId, first.clientMessageId);
      expect(turn.partAt(0), _asking, reason: 'until the answer goes on');
      expect(stateOf(yes())?.status, ActionStatus.running);
      expect(turn.activity, isNull, reason: 'the button says it is busy');
      expect(chat.pinned.value, turn);
      await _settle();
      expect(signals.single, isA<AskedSignal>());

      turn.shown.addAll(['question', 'part-0', 'done']);
      backend.last.add(_snapshot(7));
      await _settle();
      expect(turn.parts, isEmpty);
      expect(turn.activity, '생각하고 있어요');
      expect(chat.actions, isEmpty);
      expect(turn.shown, {'question'}, reason: 'the answer arrives anew');
      backend.last
        ..add(const TextDeltaEvent(0, '5번이에요'))
        ..add(const DoneEvent(turnId: 7, status: 'COMPLETED'));
      await _settle();
      expect(chat.recent, [turn]);
      expect(turn.waiting, isFalse);
      expect(textOf(turn), '5번이에요');
      expect(turn.canRate, isTrue);
    });

    test('ends with what the server says to a no', () async {
      await ask();
      backend.actionResult = _answered('알겠어요. 근무표는 읽지 않을게요.');
      final asked = backend.calls.length;
      await press(no());
      expect(backend.ran, ['no-0001']);
      expect(backend.calls, hasLength(asked), reason: 'nothing goes on');
      expect(textOf(turn), '알겠어요. 근무표는 읽지 않을게요.');
      expect(turn.waiting, isFalse);
      expect(chat.actions, isEmpty);
    });

    test('takes one reply at a time, and only once it has ended', () async {
      chat.send('이번 달 나이트 몇 번이야?');
      turn = chat.recent.single;
      backend.last
        ..add(_snapshot(7))
        ..add(const PartEvent(0, _asking));
      await _settle();
      await press(yes());
      expect(backend.ran, isEmpty, reason: 'the answer has not ended');
      backend.last.add(const DoneEvent(turnId: 7, status: 'COMPLETED'));
      await _settle();

      final held = backend.heldAction = Completer();
      final pressed = press(yes());
      await press(no());
      await press(yes());
      expect(backend.ran, ['yes-0001']);
      held.complete(_answered('이 버튼은 이미 지났어요', done: false));
      await pressed;
      expect(turn.waiting, isTrue);
      expect(stateOf(yes())?.status, ActionStatus.failed);
      expect(stateOf(yes())?.message, '이 버튼은 이미 지났어요');

      // It can be pressed again.
      backend.actionResult = RequestFail(null);
      await press(yes());
      expect(backend.ran, hasLength(2));
      expect(stateOf(yes())?.message, contains('다시 눌러'));
    });

    test('waits for the answer to another question first', () async {
      await ask();
      chat.send('다른 질문');
      final other = chat.recent.last;
      await press(yes());
      await _settle();
      expect(backend.ran, isEmpty);
      expect(
        signals.whereType<ToastSignal>().single.message,
        AssistantChatController.busyButtonText,
      );
      // A no needs no answer, and goes at once.
      backend.actionResult = _answered('알겠어요');
      await press(no());
      expect(textOf(turn), '알겠어요');
      expect(chat.active.value, other);
    });

    test('keeps a yes given while another question was asked', () async {
      await ask();
      final held = backend.heldAction = Completer();
      final pressed = press(yes());
      chat.send('다른 질문');
      final asked = backend.calls.length;
      held.complete(_answered('이제 읽을 수 있어요', resends: true));
      await pressed;
      expect(backend.calls, hasLength(asked));
      expect(turn.waiting, isTrue);
      expect(stateOf(yes())?.message, AssistantChatController.busyButtonText);
    });

    for (final (code, message) in const [
      ('ASSISTANT_DAILY_LIMIT', '오늘 질문을 모두 썼어요.'),
      ('ASSISTANT_BUSY', '앞의 질문에 아직 답하고 있어요.'),
      ('ASSISTANT_TURN_UNAVAILABLE', '답을 이어서 받을 수 없어요.'),
    ]) {
      test('waits again when it cannot go on: $code', () async {
        await ask();
        await press(yes());
        backend.last.add(ErrorEvent(code: code, message: message));
        await _settle();
        expect(chat.recent, [turn]);
        expect(chat.composer.text, isEmpty, reason: 'the question stays put');
        expect(turn.waiting, isTrue);
        expect(turn.error, isNull);
        expect(chat.busy, isFalse);
        expect(stateOf(yes())?.status, ActionStatus.failed);
        expect(stateOf(yes())?.message, message);

        final asked = backend.calls.length;
        await press(yes());
        expect(backend.calls, hasLength(asked + 1));
        expect(backend.last.kind, 'ask');
      });
    }

    test('waits again when the connection stays broken', () async {
      await ask();
      await press(yes());
      final id = backend.last.clientMessageId;
      for (var i = 0; i < 3; i++) {
        expect((backend.last.kind, backend.last.clientMessageId), ('ask', id));
        expect(turn.partAt(0), _asking);
        backend.last.fail(
          const AssistantStreamException(AssistantStreamFailure.network),
        );
        await _settle();
      }
      expect(turn.waiting, isTrue);
      expect(stateOf(yes())?.message, contains('이어서 답하지 못했어요'));
      expect(chat.busy, isFalse);
    });

    test('waits again when stopped before it went on', () async {
      await ask();
      await press(yes());
      final reads = backend.historyReads;
      backend.historyPages.add(RequestSuccess(_page([kept()])));
      chat.stop();
      await _wait(80);
      expect(turn.waiting, isTrue);
      expect(chat.actions, isEmpty);
      expect(chat.busy, isFalse);
      expect(backend.historyReads, reads + 1, reason: 'the server may be on');
      expect(chat.recent, [turn]);
    });

    test('goes on here after a yes on another phone', () async {
      backend.historyPages.add(RequestSuccess(_page([_waiting(7), _item(8)])));
      await chat.opened();
      turn = chat.recent.first;
      expect(turn.waiting, isTrue);
      backend.live.single.add(
        const LiveTurn(
          AssistantHistoryItem(
            turnId: 7,
            clientMessageId: 'c-7',
            userText: '이번 달 나이트 몇 번이야?',
            status: 'RUNNING',
            parts: [],
          ),
        ),
      );
      await _settle();
      expect((backend.last.kind, backend.last.turnId), ('follow', 7));
      expect(turn.parts, isEmpty);
      expect(turn.running, isTrue);
      expect(chat.recent.map((t) => t.turnId), [7, 8]);
      backend.last
        ..add(_snapshot(7, {0: const TextPart('5번이에요')}))
        ..add(const DoneEvent(turnId: 7, status: 'COMPLETED'));
      await _settle();
      expect(textOf(turn), '5번이에요');
    });

    test('leaves the button here alone once another phone replied', () async {
      await ask();
      backend.historyPages.add(RequestSuccess(_page([kept()])));
      await chat.opened();
      final held = backend.heldAction = Completer();
      final pressed = press(yes());
      backend.live.single.add(
        LiveTurn(
          AssistantHistoryItem(
            turnId: 7,
            clientMessageId: turn.clientMessageId,
            userText: turn.userText,
            status: 'RUNNING',
            parts: const [],
          ),
        ),
      );
      await _settle();
      final calls = backend.calls.length;
      expect(backend.last.kind, 'follow');
      held.complete(_answered('이제 읽을 수 있어요', resends: true));
      await pressed;
      expect(backend.calls, hasLength(calls), reason: 'it goes on already');
      expect(chat.actions, isEmpty);
    });

    test('is found going on further up once the chat is joined', () async {
      backend.historyPages
        ..add(RequestSuccess(_page([_item(8), _item(9)], hasMore: true)))
        ..add(RequestSuccess(_page([_waiting(7)])))
        ..add(RequestSuccess(_page([_item(8), _item(9)], hasMore: true)));
      await chat.opened();
      await chat.loadOlder();
      turn = chat.older.single;
      expect(turn.waiting, isTrue);
      backend.live.single.add(
        const LiveHello(latestTurnId: 9, runningTurnId: 7),
      );
      await _settle();
      expect(chat.older, [turn]);
      expect((backend.last.kind, backend.last.turnId), ('follow', 7));
      expect(turn.running, isTrue);
    });

    test('goes on when the history says it does', () async {
      backend.historyPages.add(RequestSuccess(_page([_waiting(7)])));
      await chat.ensureLoaded();
      turn = chat.recent.single;
      backend.historyPages.add(
        RequestSuccess(_page([_item(7, status: 'RUNNING')])),
      );
      await chat.ensureLoaded(refresh: true);
      expect((backend.last.kind, backend.last.turnId), ('follow', 7));
      expect(turn.waiting, isFalse);
    });

    test('shows a no given on another phone', () async {
      backend.historyPages.add(RequestSuccess(_page([_waiting(7)])));
      await chat.opened();
      turn = chat.recent.single;
      backend.historyPages.add(RequestSuccess(_page([_item(7)])));
      backend.live.single.add(const LiveHistoryChanged());
      await _settle();
      expect(turn.waiting, isFalse);
      expect(textOf(turn), '답 7');
    });

    test('is read again from further up after a change', () async {
      backend.historyPages
        ..add(RequestSuccess(_page([_item(8), _item(9)], hasMore: true)))
        ..add(RequestSuccess(_page([_waiting(7)])));
      await chat.opened();
      await chat.loadOlder();
      expect(chat.older.single.waiting, isTrue);

      // Read again without a change, what the user scrolled up to stays.
      backend.historyPages.add(
        RequestSuccess(_page([_item(8), _item(9)], hasMore: true)),
      );
      await chat.ensureLoaded(refresh: true);
      expect(chat.older, hasLength(1));

      backend.historyPages.add(
        RequestSuccess(_page([_item(8), _item(9)], hasMore: true)),
      );
      backend.live.single.add(const LiveHistoryChanged());
      await _settle();
      expect(chat.older, isEmpty);
      expect(chat.olderState.value, HistoryState.idle);
      backend.historyPages.add(RequestSuccess(_page([_item(7)])));
      await chat.loadOlder();
      expect(chat.older.single.waiting, isFalse);
    });
  });

  group('the conversation', () {
    Future<void> load() async {
      backend.historyPages.add(
        RequestSuccess(_page([_item(1), _item(2)], hasMore: true)),
      );
      await chat.opened();
    }

    test('is cleared here at once', () async {
      await load();
      chat.pin(chat.recent.last);
      expect(await chat.clear(), ClearOutcome.cleared);
      expect(backend.clears, 1);
      expect(chat.isEmpty, isTrue);
      expect(chat.pinned.value, isNull);
      expect(chat.historyState.value, HistoryState.ready);
      expect(chat.olderState.value, HistoryState.end);
      await chat.loadOlder();
      expect(backend.historyBefore, [null], reason: 'nothing further up');

      // What is asked next stays, whatever the next page says.
      chat.send('새 질문');
      backend.last
        ..add(_snapshot(3, {0: const TextPart('답')}))
        ..add(const DoneEvent(turnId: 3, status: 'COMPLETED'));
      await _settle();
      final asked = chat.recent.single;
      backend.historyPages.add(
        RequestSuccess(
          _page([
            AssistantHistoryItem(
              turnId: 3,
              clientMessageId: asked.clientMessageId,
              userText: '새 질문',
              status: 'COMPLETED',
              parts: const [TextPart('답')],
            ),
          ]),
        ),
      );
      await chat.ensureLoaded();
      expect(chat.recent, [asked]);
    });

    test('is not brought back by a page from before', () async {
      await load();
      final held = backend.holdHistory();
      final loading = chat.ensureLoaded(refresh: true);
      await chat.clear();
      held.complete(RequestSuccess(_page([_item(1), _item(2)])));
      await loading;
      expect(chat.isEmpty, isTrue);
      final reads = backend.historyReads;
      await chat.ensureLoaded();
      expect(backend.historyReads, reads + 1, reason: 'still to be read');
    });

    test('stays while an answer is being written', () async {
      await load();
      chat.send('질문');
      expect(await chat.clear(), ClearOutcome.busy);
      expect(backend.clears, 0);
      expect(chat.recent, hasLength(3));
    });

    test('stays when the server does not clear it', () async {
      await load();
      backend.clearResult = RequestFail(null);
      expect(await chat.clear(), ClearOutcome.failed);
      // Another phone's answer is being written.
      backend.clearResult = RequestFail(
        const Response(statusCode: 409, bodyString: '{}'),
      );
      expect(await chat.clear(), ClearOutcome.busy);
      expect(chat.recent, hasLength(2));
    });

    test('goes here when it was cleared on another phone', () async {
      await load();
      // One the server never took.
      chat.send('못 보낸 질문');
      backend.last.add(
        const ErrorEvent(code: 'ASSISTANT_DAILY_LIMIT', message: '오늘은 다 썼어요'),
      );
      await _settle();
      expect(chat.recent, hasLength(3));

      // The first try to read it anew fails, and the next makes up for it.
      backend.historyPages.add(RequestFail(null));
      backend.live.single.add(const LiveHistoryChanged());
      await _settle();
      expect(chat.recent, hasLength(3));
      backend.historyPages.add(RequestSuccess(_page(const [])));
      await chat.ensureLoaded();
      expect(chat.isEmpty, isTrue);
    });

    test('goes here too when that was not heard of', () async {
      await load();
      backend.historyPages.add(RequestSuccess(_page(const [])));
      await chat.ensureLoaded(refresh: true);
      expect(chat.isEmpty, isTrue);
    });

    test('keeps what the server took after an empty page was asked '
        'for', () async {
      final held = backend.holdHistory();
      final loading = chat.ensureLoaded();
      chat.send('질문');
      backend.last
        ..add(_snapshot(1, {0: const TextPart('답')}))
        ..add(const DoneEvent(turnId: 1, status: 'COMPLETED'));
      await _settle();
      held.complete(RequestSuccess(_page(const [])));
      await loading;
      expect(chat.recent.single.turnId, 1);
    });
  });

  test('a question goes once what it draws on has gone', () async {
    final sent = Completer<void>();
    final chat = AssistantChatController(
      backend: backend,
      beforeAsking: () => sent.future,
    );
    chat.onStart();
    addTearDown(chat.onDelete.call);
    chat.send('이번 달 나이트 몇 번이야?');
    await _settle();
    expect(backend.calls, isEmpty);
    expect(chat.recent.single.activity, '생각하고 있어요');
    // It goes even when that failed.
    sent.completeError(StateError('offline'));
    await _settle();
    expect(backend.last.kind, 'ask');
    backend.last.add(_snapshot(1, {0: const TextPart('5번이에요')}));
    await _settle();
    expect(chat.recent.single.turnId, 1);
  });

  group('what the user puts in a widget', () {
    Future<ChatTurn> loadCalculator({
      Map<String, AssistantWidgetInputs> inputs = const {},
    }) async {
      backend.historyPages.add(
        RequestSuccess(
          AssistantHistoryPage(
            items: [_calculatorTurn(7, inputs: inputs)],
            hasMore: false,
          ),
        ),
      );
      await chat.ensureLoaded();
      return chat.recent.single;
    }

    test('is saved once, a moment after the user stops', () async {
      final turn = await loadCalculator();
      final runtime = _draw(chat, turn);
      runtime.set('volume', 1200);
      runtime.set('volume', 1500);
      expect(backend.saved, isEmpty, reason: 'not while the user goes on');
      await _wait();

      final (turnId, widgetId, inputs, deviceId) = backend.saved.single;
      expect((turnId, widgetId, deviceId), (7, 'w_calc', chat.deviceId));
      expect(inputs, {
        'state': {'volume': 1500, 'hours': 8},
      });
      expect(turn.widgetInputs['w_calc']?.revision, 1);
      expect(
        RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(chat.deviceId),
        isTrue,
        reason: 'as the server takes it',
      );
    });

    test('that the history brings shows when the widget is drawn', () async {
      final turn = await loadCalculator(inputs: {'w_calc': _volume(1800, 3)});
      expect(_draw(chat, turn).value('volume'), 1800);
      expect(backend.saved, isEmpty, reason: 'taking it in is no change');
    });

    test('that a later history brings shows, unless it is older or changed '
        'here and not saved yet', () async {
      final turn = await loadCalculator(inputs: {'w_calc': _volume(1800, 3)});
      final runtime = _draw(chat, turn);
      Future<void> refresh(AssistantWidgetInputs inputs) {
        backend.historyPages.add(
          RequestSuccess(
            AssistantHistoryPage(
              items: [
                _calculatorTurn(7, inputs: {'w_calc': inputs}),
              ],
              hasMore: false,
            ),
          ),
        );
        return chat.ensureLoaded(refresh: true);
      }

      await refresh(_volume(2000, 4));
      expect(runtime.value('volume'), 2000);
      await refresh(_volume(900, 2));
      expect(runtime.value('volume'), 2000, reason: 'older');

      backend.saveResults.add(RequestSuccess(7));
      runtime.set('volume', 2500);
      await refresh(_volume(600, 6));
      expect(runtime.value('volume'), 2500, reason: 'the change here is newer');
      await _wait();
      expect(backend.saved.single.$3['state'], {'volume': 2500, 'hours': 8});
      expect(turn.widgetInputs['w_calc']?.revision, 7);
      await refresh(_volume(600, 6));
      expect(runtime.value('volume'), 2500, reason: 'older than what was kept');
    });

    test('on another phone shows here unless it is older, from here, or '
        'changed here and not saved yet', () async {
      final turn = await loadCalculator(inputs: {'w_calc': _volume(1800, 3)});
      final runtime = _draw(chat, turn);
      await chat.opened();
      final live = backend.live.single;

      live.add(
        LiveWidgetInputs(
          turnId: 7,
          widgetId: 'w_calc',
          inputs: _volume(2000, 4),
          deviceId: 'tablet',
        ),
      );
      await _settle();
      expect(runtime.value('volume'), 2000);
      expect(turn.widgetInputs['w_calc']?.revision, 4);

      live
        ..add(
          LiveWidgetInputs(
            turnId: 7,
            widgetId: 'w_calc',
            inputs: _volume(900, 2),
            deviceId: 'tablet',
          ),
        )
        ..add(
          LiveWidgetInputs(
            turnId: 7,
            widgetId: 'w_calc',
            inputs: _volume(900, 5),
            deviceId: chat.deviceId,
          ),
        );
      await _settle();
      expect(runtime.value('volume'), 2000, reason: 'older, or sent from here');
      expect(turn.widgetInputs['w_calc']?.revision, 5);

      backend.saveResults.add(RequestSuccess(7));
      runtime.set('volume', 2500);
      live.add(
        LiveWidgetInputs(
          turnId: 7,
          widgetId: 'w_calc',
          inputs: _volume(600, 6),
          deviceId: 'tablet',
        ),
      );
      await _settle();
      expect(runtime.value('volume'), 2500, reason: 'the change here is newer');
      await _wait();
      expect(backend.saved.single.$3['state'], {'volume': 2500, 'hours': 8});
      expect(turn.widgetInputs['w_calc']?.revision, 7);

      // A refreshed history with what was kept meanwhile elsewhere.
      backend.historyPages.add(
        RequestSuccess(
          AssistantHistoryPage(
            items: [
              _calculatorTurn(7, inputs: {'w_calc': _volume(3000, 8)}),
            ],
            hasMore: false,
          ),
        ),
      );
      await chat.ensureLoaded(refresh: true);
      expect(runtime.value('volume'), 3000);
    });
  });

  group('the live events', () {
    test('catch up with the history when joined, and follow a question '
        'asked on another phone', () async {
      await chat.opened();
      expect(backend.historyReads, 1);
      final live = backend.live.single;
      live.add(const LiveHello(latestTurnId: 11));
      await _settle();
      expect(backend.historyReads, 2, reason: 'what came before joining');

      live.add(
        LiveTurn(
          AssistantHistoryItem(
            turnId: 12,
            clientMessageId: 'phone-1',
            userText: '다른 폰에서 한 질문',
            status: 'RUNNING',
            parts: const [],
            createdAt: DateTime(2026, 12, 22, 9),
          ),
        ),
      );
      await _settle();
      final turn = chat.recent.single;
      expect(turn.userText, '다른 폰에서 한 질문');
      expect(turn.running, isTrue);
      expect(signals.whereType<ArrivedSignal>().single.turn, turn);
      expect((backend.last.kind, backend.last.turnId), ('follow', 12));

      backend.last.add(_snapshot(12, {0: const TextPart('답이에요')}));
      backend.last.add(const DoneEvent(turnId: 12, status: 'COMPLETED'));
      await _settle();
      expect(turn.phase, TurnPhase.finished);
      expect((turn.partAt(0)! as TextPart).text, '답이에요');
    });

    test('leave out a question asked here, or one shown already', () async {
      await chat.opened();
      chat.send('여기서 한 질문');
      final asked = chat.recent.single;
      backend.last.add(_snapshot(20));
      await _settle();
      final calls = backend.calls.length;

      backend.live.single
        ..add(
          LiveTurn(
            AssistantHistoryItem(
              turnId: 20,
              clientMessageId: asked.clientMessageId,
              userText: '여기서 한 질문',
              status: 'RUNNING',
              parts: const [],
            ),
          ),
        )
        ..add(
          LiveTurn(
            AssistantHistoryItem(
              turnId: 19,
              clientMessageId: 'phone-old',
              userText: '예전 질문',
              status: 'RUNNING',
              parts: const [],
            ),
          ),
        );
      await _settle();
      expect(chat.recent, [asked]);
      expect(backend.calls, hasLength(calls));
    });

    test('wait for the answer coming here before following others, '
        'one by one', () async {
      await chat.opened();
      chat.send('첫 질문');
      backend.last.add(_snapshot(30));
      await _settle();
      final calls = backend.calls.length;
      for (final id in [31, 32]) {
        backend.live.single.add(
          LiveTurn(
            AssistantHistoryItem(
              turnId: id,
              clientMessageId: 'phone-$id',
              userText: '다른 폰 질문 $id',
              status: 'RUNNING',
              parts: const [],
            ),
          ),
        );
      }
      await _settle();
      expect(chat.recent, hasLength(3));
      expect(backend.calls, hasLength(calls), reason: 'still on the first');

      backend.last.add(const DoneEvent(turnId: 30, status: 'COMPLETED'));
      await _settle();
      expect((backend.last.kind, backend.last.turnId), ('follow', 31));
      backend.last.add(_snapshot(31, {0: const TextPart('답')}));
      backend.last.add(const DoneEvent(turnId: 31, status: 'COMPLETED'));
      await _settle();
      expect((backend.last.kind, backend.last.turnId), ('follow', 32));
    });

    test('join again after a break, and stop with the screen', () async {
      await chat.opened();
      backend.live.single.close();
      await _wait();
      expect(backend.live, hasLength(2), reason: 'joined again');

      chat.left();
      await _settle();
      expect(backend.live.last.hasListener, isFalse);
      await _wait();
      expect(backend.live, hasLength(2));
    });

    test('stop while the app is away and join again on return', () async {
      await chat.opened();
      chat.didChangeAppLifecycleState(AppLifecycleState.paused);
      await _settle();
      expect(backend.live.single.hasListener, isFalse);

      chat.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(backend.live, hasLength(2));
      expect(backend.live.last.hasListener, isTrue);
    });

    test('are not asked for again from a server without them until the '
        'chat opens anew', () async {
      await chat.opened();
      backend.live.single
        ..addError(
          const AssistantStreamException(AssistantStreamFailure.notFound),
        )
        ..close();
      await _wait();
      expect(backend.live, hasLength(1));

      chat.left();
      backend.liveRefused = true;
      await chat.opened();
      expect(backend.live, hasLength(1), reason: 'a backend without them');
    });
  });
}
