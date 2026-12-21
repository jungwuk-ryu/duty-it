import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_stream_client.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// A stream the test writes to, one per call to the server.
class _Call {
  _Call(this.kind, {this.clientMessageId, this.turnId});

  final String kind;
  final String? clientMessageId;
  final int? turnId;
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
  final saved = <(int, String, Map<String, Object?>, String?)>[];
  final saveResults = Queue<RequestResult<int>>();
  RequestResult<bool> cancelResult = RequestSuccess(true);
  RequestResult<bool> rateResult = RequestSuccess(true);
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
    final call = _Call('ask', clientMessageId: clientMessageId);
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
    return rateResult;
  }

  @override
  Future<RequestResult<AssistantActionResult>> runAction(
    String actionId,
  ) async {
    ran.add(actionId);
    return actionResult;
  }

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
  AssistantStatus? status;

  setUp(() {
    Get.testMode = true;
    backend = _FakeBackend();
    quotas = [];
    effects = [];
    signals = [];
    status = null;
    chat = AssistantChatController(
      backend: backend,
      refreshStatus: ({bool force = false}) async => status,
      onQuota: quotas.add,
      onEffect: effects.add,
      retryDelays: const [Duration.zero, Duration.zero],
      unavailableRetryDelays: const [Duration.zero, Duration.zero],
      stopTimeout: const Duration(milliseconds: 50),
      widgetSaveDelay: const Duration(milliseconds: 10),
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

  test('the daily limit cannot be retried', () async {
    chat.send('질문');
    backend.last.add(
      const ErrorEvent(code: 'ASSISTANT_DAILY_LIMIT', message: '오늘은 다 썼어요'),
    );
    await _settle();
    final turn = chat.recent.single;
    expect(turn.error?.isDailyLimit, isTrue);
    expect(turn.error?.canRetry, isFalse);
    chat.retry(turn);
    expect(backend.calls, hasLength(1));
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
  });
}
