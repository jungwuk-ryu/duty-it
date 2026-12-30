import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/controllers/widget_input_sync.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_stream_client.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_live_event.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

enum HistoryState { idle, loading, ready, failed, end }

/// Something the chat screen should do once, rather than show as state.
sealed class ChatSignal {
  const ChatSignal();
}

/// A question was just asked: bring it to the top of the screen.
final class AskedSignal extends ChatSignal {
  const AskedSignal(this.turn);

  final ChatTurn turn;
}

/// A question was asked on another of the user's phones, and its answer is
/// coming here too.
final class ArrivedSignal extends ChatSignal {
  const ArrivedSignal(this.turn);

  final ChatTurn turn;
}

/// A short note, such as why a question could not be sent.
final class ToastSignal extends ChatSignal {
  const ToastSignal(this.message, {this.done = false});

  final String message;

  /// It confirms a change, rather than telling of a problem.
  final bool done;
}

enum ActionStatus { running, done, failed }

/// Where a button that the server carries out is.
class ActionState {
  const ActionState(this.status, [this.message]);

  final ActionStatus status;
  final String? message;
}

/// How clearing the conversation went. An answer being written holds it back.
enum ClearOutcome { cleared, busy, failed }

/// What the server changed for the user while answering or on a button, for
/// the app's own lists to catch up on.
class AssistantEffect {
  const AssistantEffect({
    this.bookmarks = false,
    this.alerts = false,
    this.kind,
    this.target,
  });

  final bool bookmarks;
  final bool alerts;

  /// For a widget's button: bookmark, unbookmark, subscribe or unsubscribe.
  final String? kind;

  /// For a widget's button: what it was about, such as `job:12`.
  final String? target;
}

/// One account's conversation with the assistant. It outlives the chat
/// screen, so that an answer keeps coming while the screen is closed and is
/// there when it opens again.
class AssistantChatController extends GetxController
    with WidgetsBindingObserver {
  AssistantChatController({
    required this.backend,
    this.refreshStatus,
    this.onQuota,
    this.onUsedUp,
    this.onUnsupported,
    this.onEffect,
    this.beforeAsking,
    List<Duration>? retryDelays,
    this.unavailableRetryDelays = defaultUnavailableRetryDelays,
    this.pageSize = 20,
    this.stopTimeout = const Duration(seconds: 12),
    this.widgetSaveDelay = const Duration(milliseconds: 700),
    this.liveRetryDelays = defaultLiveRetryDelays,
  }) : retryDelays = retryDelays ?? defaultRetryDelays;

  static const defaultRetryDelays = [
    Duration(milliseconds: 600),
    Duration(milliseconds: 1500),
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 10),
  ];

  /// How long to wait each time no server could hand an answer over, while
  /// the one writing it may still finish it, as while a new version rolls
  /// out.
  static const defaultUnavailableRetryDelays = [
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 12),
  ];

  /// How long to wait each time the live events broke, the last again and
  /// again while the chat stays open.
  static const defaultLiveRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 8),
    Duration(seconds: 20),
    Duration(seconds: 45),
  ];

  static const failedText = '앗.. 답을 만드는 중에 문제가 생겼어요. 잠시 후 다시 시도해 주세요.';
  static const busyText = '앞의 질문에 아직 답하고 있어요. 답이 끝나면 다시 보내 주세요.';
  static const busyButtonText = '앞의 질문에 아직 답하고 있어요. 답이 끝나면 다시 눌러 주세요.';

  final AssistantBackend backend;

  /// Reads the assistant's state again, as the app keeps it.
  final Future<AssistantStatus?> Function({bool force})? refreshStatus;
  final void Function(AssistantQuota quota)? onQuota;

  /// The day's questions are used up.
  final void Function()? onUsedUp;

  /// This server has no assistant after all.
  final void Function()? onUnsupported;
  final void Function(AssistantEffect effect)? onEffect;

  /// Has what an answer may draw on reach the server before the question
  /// does. Null when there is nothing to wait for.
  final Future<void>? Function()? beforeAsking;
  final List<Duration> retryDelays;
  final List<Duration> unavailableRetryDelays;
  final int pageSize;

  /// How long to wait for a stopped answer to say it stopped.
  final Duration stopTimeout;

  /// How long after the user last changed a widget it is saved.
  final Duration widgetSaveDelay;
  final List<Duration> liveRetryDelays;

  /// This app run, as the server tells the user's other phones where a
  /// change came from: one that came from here is not taken in again.
  final String deviceId = 'app-${_randomText(16)}';

  late final _inputs = WidgetInputSync(
    save: (turnId, widgetId, inputs) => backend.saveWidgetInputs(
      turnId,
      widgetId,
      inputs: inputs,
      deviceId: deviceId,
    ),
    onSaved: _widgetSaved,
    delay: widgetSaveDelay,
  );

  /// Turns from before the latest page, newest first: the list grows upward
  /// from where they meet.
  final older = <ChatTurn>[].obs;

  /// The latest page and what was asked since, oldest first.
  final recent = <ChatTurn>[].obs;
  final historyState = HistoryState.idle.obs;
  final olderState = HistoryState.idle.obs;

  /// The turn whose answer is coming.
  final active = Rxn<ChatTurn>();

  /// The latest question asked here: the screen keeps it at the top while
  /// its answer grows below it.
  final pinned = Rxn<ChatTurn>();

  /// Buttons that the server carries out, by their id.
  final actions = <String, ActionState>{}.obs;

  /// What the answers here showed of the item [ref] names, as `job:12`: the
  /// newest that showed it.
  Map<String, dynamic>? entity(String ref) {
    for (final turn in [...recent.reversed, ...older]) {
      final data = turn.entities[ref];
      if (data != null) return data;
    }
    return null;
  }

  final composer = TextEditingController();

  final _signals = StreamController<ChatSignal>.broadcast();
  Stream<ChatSignal> get signals => _signals.stream;

  bool _hasMore = false;
  int? _nextBefore;
  DateTime? _loadedAt;
  Future<void>? _loading;

  /// How often this app heard that what the server keeps has changed other
  /// than by a question, and how often it had when the history was last read.
  int _changes = 0;
  int _changesRead = 0;
  StreamSubscription<AssistantStreamEvent>? _subscription;
  int _generation = 0;
  int _attempt = 0;

  /// How often no server could hand each answer over. Counted apart from
  /// broken connections, since each such refusal comes after a snapshot.
  final _unavailable = Expando<int>();

  /// A snapshot that would take away all an answer shows, kept back until
  /// the next event says whether it holds.
  SnapshotEvent? _held;

  Timer? _retryTimer;
  Timer? _stopTimer;
  DateTime? _pausedAt;
  final _ratings = <ChatTurn, int>{};

  /// The answers whose rating is on its way to the server.
  final _rating = <ChatTurn>{};

  /// The answers rated since the page of the history coming now was asked
  /// for, or being rated then: the page may not have those ratings.
  final _justRated = <ChatTurn>{};

  static final _random = Random.secure();
  static const _alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

  /// A new id for a question, unique enough that the server can tell a
  /// question sent again after a dropped connection from a new one.
  static String newClientMessageId() {
    final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return 'app.$time.${_randomText(12)}';
  }

  static String _randomText(int length) => String.fromCharCodes([
    for (var i = 0; i < length; i++)
      _alphabet.codeUnitAt(_random.nextInt(_alphabet.length)),
  ]);

  Iterable<ChatTurn> get turns => [...older.reversed, ...recent];

  bool get isEmpty => older.isEmpty && recent.isEmpty;

  bool get busy => active.value?.running ?? false;

  ChatTurn? get latest =>
      recent.isNotEmpty ? recent.last : (older.isNotEmpty ? older.first : null);

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _stopTimer?.cancel();
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _stopListening();
    _inputs.close();
    composer.dispose();
    unawaited(_signals.close());
    super.onClose();
  }

  void _toast(String message, {bool done = false}) {
    if (!_signals.isClosed) _signals.add(ToastSignal(message, done: done));
  }

  Future<RequestResult<T>> _guard<T>(
    Future<RequestResult<T>> Function() call,
  ) async {
    try {
      return await call();
    } catch (_) {
      return RequestFail(null);
    }
  }

  static bool _missing(RequestFail fail) => fail.response?.statusCode == 404;

  /// The chat screen opened: the turn kept at the top since the last visit
  /// lets go once its answer has ended, the history catches up, and what
  /// happens on the user's other phones shows as it does. Each call is
  /// matched by [left].
  Future<void> opened() {
    if (pinned.value case final turn? when !turn.running) pinned.value = null;
    if (isClosed) return Future.value();
    _viewers++;
    // A server that had no live events before may have them now.
    _liveRefused = false;
    _listen();
    return ensureLoaded();
  }

  /// The chat screen closed.
  void left() {
    if (_viewers > 0) _viewers--;
    if (_viewers == 0) _stopListening();
  }

  /// Keeps [turn] at the top while its answer grows below it, as a question
  /// asked here.
  void pin(ChatTurn turn) {
    if (!isClosed) pinned.value = turn;
  }

  // ---------- History ----------

  /// Loads the latest page, unless it loaded a moment ago.
  Future<void> ensureLoaded({bool refresh = false}) {
    if (isClosed) return Future.value();
    if (_loading case final loading?) return loading;
    if (_changes != _changesRead) refresh = true;
    final loadedAt = _loadedAt;
    final fresh =
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < const Duration(minutes: 2);
    if (!refresh && fresh && historyState.value == HistoryState.ready) {
      return Future.value();
    }
    // An answer coming in now is newer than any page.
    if (!refresh && busy && historyState.value == HistoryState.ready) {
      return Future.value();
    }
    return _loading = _loadLatest().whenComplete(() => _loading = null);
  }

  Future<void> _loadLatest() async {
    if (isEmpty) historyState.value = HistoryState.loading;
    _justRated.retainAll(_rating);
    final changes = _changes;
    final newest = _newestNamed;
    final result = await _guard(() => backend.history(size: pageSize));
    // Read again by whoever heard of a change meanwhile: this page may still
    // have what is gone by now.
    if (isClosed || changes != _changes) return;
    switch (result) {
      case RequestSuccess(:final data):
        _merge(data, newest);
        _changesRead = changes;
        _loadedAt = DateTime.now();
        historyState.value = HistoryState.ready;
      case RequestFail():
        if (_missing(result)) onUnsupported?.call();
        historyState.value = isEmpty ? HistoryState.failed : HistoryState.ready;
    }
  }

  /// The newest turn the server has named to this app, if any.
  int? get _newestNamed => turns
      .map((turn) => turn.turnId)
      .nonNulls
      .fold(null, (newest, id) => max(newest ?? id, id));

  /// Has the server forget the conversation, and this app with it.
  Future<ClearOutcome> clear() async {
    if (busy) return ClearOutcome.busy;
    final result = await _guard(backend.clearHistory);
    if (isClosed) return ClearOutcome.failed;
    if (result case RequestFail(:final response)) {
      return response?.statusCode == 409
          ? ClearOutcome.busy
          : ClearOutcome.failed;
    }
    // A page on its way may be from before.
    _changes++;
    // Asked while the server cleared the rest: it stays.
    recent.removeWhere((turn) => !turn.running);
    older.clear();
    actions.clear();
    if (pinned.value case final turn? when !recent.contains(turn)) {
      pinned.value = null;
    }
    _hasMore = false;
    _nextBefore = null;
    historyState.value = HistoryState.ready;
    olderState.value = HistoryState.end;
    _toast('대화를 지웠어요', done: true);
    return ClearOutcome.cleared;
  }

  /// Puts the latest page in place of what was shown, keeping the turns this
  /// app already has (and their state) and those the page does not have yet.
  /// [asked] is the newest turn the server had named when the page was asked
  /// for.
  void _merge(AssistantHistoryPage page, int? asked) {
    final known = {for (final turn in turns) turn.clientMessageId: turn};
    // A page that reaches back into what is shown, as when the history
    // catches up after a while away: the turns shown before it stay, and so
    // does where to load more from, instead of the list losing what the user
    // scrolled up to.
    final oldest = page.items.isEmpty ? null : page.items.first.turnId;
    final shownNewest = _newestNamed;
    final joins =
        page.hasMore &&
        oldest != null &&
        shownNewest != null &&
        oldest <= shownNewest;
    final before = [
      if (joins)
        for (final turn in turns)
          if (turn.turnId case final id? when id < oldest) turn,
    ];
    // What changed may be an answer that waited there: read again as the
    // user scrolls up.
    if (_changes != _changesRead && before.any((turn) => turn.waiting)) {
      before.clear();
    }
    final merged = <ChatTurn>[];
    for (final item in page.items) {
      final existing = known.remove(item.clientMessageId);
      if (existing == null) {
        merged.add(ChatTurn.fromHistory(item));
        continue;
      }
      // What comes in on the stream is newer than the page, and an answer
      // that ended here is already whole: its parts keep their slots.
      if (existing != active.value) {
        if (existing.phase != TurnPhase.finished) {
          // No server could hand it over: it stays as it failed until the
          // server says it ended, instead of being followed again.
          if (!_gaveUp(existing) || item.status != 'RUNNING') {
            existing.absorb(item);
          }
        } else if (existing.turnId == null && existing.stopped) {
          // Stopped here before the server named it, though the server took
          // the question: it is stopped there too, or shows what it kept.
          if (item.status == 'RUNNING') {
            unawaited(_guard(() => backend.cancel(item.turnId)));
          } else {
            existing.absorb(item);
          }
        } else if (existing.waiting && !item.waiting) {
          // The user answered its card on another phone.
          _forgetButtons(existing);
          if (item.status == 'RUNNING') {
            existing.goOn();
          } else {
            existing.absorb(item);
          }
        } else if (existing.feedback != item.feedback &&
            !_justRated.contains(existing)) {
          existing.setFeedback(item.feedback);
        }
      }
      for (final MapEntry(:key, :value) in item.widgetInputs.entries) {
        _takeWidgetInputs(existing, key, value);
      }
      merged.add(existing);
    }
    // No turn at all, though it had one before: the conversation was cleared
    // on another phone, and with it the questions the server never took.
    final cleared = page.items.isEmpty && asked != null;
    final newest = page.items.isEmpty ? asked : page.items.last.turnId;
    for (final turn in recent) {
      if (!known.containsKey(turn.clientMessageId)) continue;
      // Asked here and not in the page yet, or turned down and never kept.
      final id = turn.turnId;
      final isNew = id == null ? !cleared : newest == null || id > newest;
      if (isNew || turn.running) merged.add(turn);
    }
    older.assignAll(before.reversed);
    recent.assignAll(merged);
    // Where to load more from: before the oldest turn shown.
    if (before.isEmpty) {
      _hasMore = page.hasMore;
      _nextBefore = page.nextBefore;
      olderState.value = _hasMore ? HistoryState.idle : HistoryState.end;
    }
    if (pinned.value case final turn? when !turns.contains(turn)) {
      pinned.value = null;
    }

    // An answer still being written, from before the app last closed or
    // since the user said yes to its card on another phone.
    for (final turn in merged.reversed) {
      if (turn.running && turn.turnId != null) _follow(turn);
    }
  }

  /// Loads the page before the oldest turn shown.
  Future<void> loadOlder() async {
    if (isClosed ||
        !_hasMore ||
        _nextBefore == null ||
        olderState.value == HistoryState.loading) {
      return;
    }
    olderState.value = HistoryState.loading;
    final before = _nextBefore;
    final result = await _guard(
      () => backend.history(before: before, size: pageSize),
    );
    if (isClosed || before != _nextBefore) return;
    switch (result) {
      case RequestSuccess(:final data):
        final known = {for (final turn in turns) turn.clientMessageId};
        older.addAll([
          for (final item in data.items.reversed)
            if (!known.contains(item.clientMessageId))
              ChatTurn.fromHistory(item),
        ]);
        _hasMore = data.hasMore;
        _nextBefore = data.nextBefore;
        olderState.value = _hasMore ? HistoryState.idle : HistoryState.end;
      case RequestFail():
        olderState.value = HistoryState.failed;
    }
  }

  // ---------- Asking ----------

  /// Asks [text], seen from [screen] and the item [ref] on it. False when it
  /// could not be asked now, and the text stays where it is.
  bool send(String text, {String? screen, String? ref}) {
    // What could tell who a patient is stays on this phone.
    final question = PatientWords.of(text.trim()).covered;
    if (isClosed || question.isEmpty) return false;
    if (busy) {
      _toast(busyText);
      return false;
    }
    final turn = ChatTurn(
      clientMessageId: newClientMessageId(),
      userText: question,
      screen: screen,
      ref: ref,
      live: true,
    );
    recent.add(turn);
    pinned.value = turn;
    _attempt = 0;
    if (!_signals.isClosed) _signals.add(AskedSignal(turn));
    _run(turn);
    return true;
  }

  /// Tries a turn that failed again: asks anew when the server turned it
  /// down, and otherwise joins its answer again. One the day had no room for
  /// is asked anew once there is.
  void retry(ChatTurn turn) {
    if (isClosed || turn.phase != TurnPhase.failed) return;
    final error = turn.error;
    if (error == null || !error.canRetry && !error.isDailyLimit) return;
    if (busy && active.value != turn) {
      _toast(busyText);
      return;
    }
    _attempt = 0;
    if (turn.turnId == null && error.code != TurnError.network) {
      turn.renew(newClientMessageId());
    } else {
      turn.markSending();
    }
    _run(turn);
  }

  /// Takes back a question that was turned down, to ask it some other time.
  void takeBack(ChatTurn turn) {
    if (isClosed || turn.phase != TurnPhase.failed || turn.turnId != null) {
      return;
    }
    _withdraw(turn);
    _toast('질문은 입력칸에 적어 뒀어요');
  }

  void _run(ChatTurn turn) {
    _retryTimer?.cancel();
    _held = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    final generation = ++_generation;
    active.value = turn;
    final turnId = turn.turnId;
    final Stream<AssistantStreamEvent> stream;
    try {
      // An answer that waited on the user goes on when its question is sent
      // once more, under the id it has.
      stream = turnId == null || turn.resuming
          ? _ask(turn)
          : backend.follow(turnId);
    } catch (error) {
      _onStreamError(turn, error);
      return;
    }
    _subscription = stream.listen(
      (event) {
        if (generation == _generation) _onEvent(turn, event);
      },
      onError: (Object error) {
        if (generation == _generation) _onStreamError(turn, error);
      },
      onDone: () {
        if (generation == _generation) _onStreamDone(turn);
      },
      cancelOnError: true,
    );
  }

  Stream<AssistantStreamEvent> _ask(ChatTurn turn) {
    Stream<AssistantStreamEvent> ask() => backend.ask(
      clientMessageId: turn.clientMessageId,
      text: turn.userText,
      screen: turn.screen,
      ref: turn.ref,
    );
    final ready = beforeAsking?.call();
    return ready == null ? ask() : _askAfter(ready, ask);
  }

  static Stream<AssistantStreamEvent> _askAfter(
    Future<void> ready,
    Stream<AssistantStreamEvent> Function() ask,
  ) async* {
    try {
      await ready;
    } catch (_) {
      // The question goes all the same.
    }
    yield* ask();
  }

  /// Takes in the answer being written for [turn], once the one coming now
  /// has ended.
  void _follow(ChatTurn turn) {
    if (active.value == null) {
      _attempt = 0;
      _run(turn);
    } else if (active.value != turn && !_queued.contains(turn)) {
      _queued.add(turn);
    }
  }

  /// Stops listening to the current stream without touching its turn.
  void _detach() {
    _generation++;
    _held = null;
    _retryTimer?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _release(ChatTurn turn) {
    _stopTimer?.cancel();
    if (active.value == turn) active.value = null;
    // Questions asked on other phones while this answer came, in turn.
    if (isClosed || active.value != null) return;
    while (_queued.isNotEmpty) {
      final next = _queued.removeAt(0);
      if (next.running && (recent.contains(next) || older.contains(next))) {
        _attempt = 0;
        _run(next);
        return;
      }
    }
  }

  void _onEvent(ChatTurn turn, AssistantStreamEvent event) {
    // A server asked for an answer that another one was writing has none of
    // it: it sends an empty snapshot and then says it cannot hand the answer
    // over, and what the answer showed stays. Any other event means the
    // snapshot holds, as for an answer that ended with nothing kept.
    final held = _held;
    _held = null;
    if (held != null && !_isUnavailable(event)) _applySnapshot(turn, held);
    switch (event) {
      case SnapshotEvent():
        _attempt = 0;
        if (event.parts.isEmpty && turn.parts.isNotEmpty && !turn.resuming) {
          _held = event;
        } else {
          _applySnapshot(turn, event);
        }
      case StatusEvent(:final text):
        turn.setStatus(text);
      case TextDeltaEvent(:final part, :final text):
        turn.appendText(part, text);
      case TextReplaceEvent(:final part, :final text):
        turn.replaceText(part, text);
      case PartEvent(:final part, :final value):
        turn.setPart(part, value);
      case DoneEvent():
        _finish(turn, event);
      case ErrorEvent():
        _onRefused(turn, event);
    }
  }

  void _applySnapshot(ChatTurn turn, SnapshotEvent snapshot) {
    if (turn.resuming) _forgetButtons(turn);
    turn.applySnapshot(
      turnId: snapshot.turnId,
      createdAt: snapshot.createdAt,
      statusText: snapshot.statusText,
      parts: snapshot.parts,
    );
    if (turn.stopRequested) unawaited(_cancelOnServer(turn));
  }

  static bool _isUnavailable(AssistantStreamEvent event) =>
      event is ErrorEvent && event.code == 'ASSISTANT_TURN_UNAVAILABLE';

  /// No server could hand this answer over, when this app last asked.
  static bool _gaveUp(ChatTurn turn) =>
      turn.phase == TurnPhase.failed &&
      turn.error?.code == 'ASSISTANT_TURN_UNAVAILABLE';

  void _finish(ChatTurn turn, DoneEvent done) {
    _detach();
    turn.finish(done.status);
    _release(turn);
    if (done.quota case final quota?) onQuota?.call(quota);
    if (turn.touchedBookmarks || turn.touchedAlerts) {
      onEffect?.call(
        AssistantEffect(
          bookmarks: turn.touchedBookmarks,
          alerts: turn.touchedAlerts,
        ),
      );
    }
  }

  void _onRefused(ChatTurn turn, ErrorEvent error) {
    _detach();
    final accepted = turn.turnId != null;
    final message = error.message.isEmpty ? failedText : error.message;
    if (turn.resuming) {
      _waitAgain(turn, message);
      unawaited(
        error.code == 'ASSISTANT_BUSY'
            ? _joinRunning()
            : refreshStatus?.call(force: true),
      );
      return;
    }
    switch (error.code) {
      case 'ASSISTANT_BUSY' when !accepted:
        _withdraw(turn);
        _toast(message);
        unawaited(_joinRunning());
      case 'INVALID_REQUEST' when !accepted:
        _withdraw(turn);
        _toast(message);
      case 'ASSISTANT_DAILY_LIMIT':
        onUsedUp?.call();
        turn.fail(
          TurnError(code: error.code, message: message, canRetry: false),
        );
        unawaited(refreshStatus?.call(force: true));
      case 'ASSISTANT_TURN_UNAVAILABLE'
          when (_unavailable[turn] ?? 0) < unavailableRetryDelays.length:
        // Another server may still finish it, as while a new version rolls
        // out.
        final tries = _unavailable[turn] ?? 0;
        _unavailable[turn] = tries + 1;
        turn.markReconnecting();
        _retryTimer = Timer(unavailableRetryDelays[tries], () {
          if (!isClosed && active.value == turn) _run(turn);
        });
        return;
      case 'ASSISTANT_TURN_UNAVAILABLE' || 'NOT_FOUND' when accepted:
        turn.fail(
          TurnError(code: error.code, message: message, notCounted: false),
        );
        unawaited(ensureLoaded(refresh: true));
      default:
        turn.fail(
          TurnError(
            code: error.code,
            message: message,
            retryAfterSeconds: error.retryAfterSeconds,
            notCounted: !accepted,
          ),
        );
        unawaited(refreshStatus?.call(force: true));
    }
    _release(turn);
  }

  /// Takes back a question the server would not take, and puts it back
  /// where it was typed, before what has been typed there since.
  void _withdraw(ChatTurn turn) {
    recent.remove(turn);
    if (pinned.value == turn) pinned.value = null;
    final since = composer.text;
    final text = since.trim().isEmpty
        ? turn.userText
        : '${turn.userText}\n$since';
    composer.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Follows the answer the server is busy with, asked elsewhere.
  Future<void> _joinRunning() async {
    final status = await refreshStatus?.call(force: true);
    final runningId = status?.runningTurnId;
    if (isClosed || runningId == null || busy) return;
    for (final turn in turns) {
      if (turn.turnId == runningId) {
        // No server could hand it over a moment ago: the question that was
        // turned away is back in the field, to send once it has ended.
        if (_gaveUp(turn)) return;
        if (turn.waiting) {
          _followOn(turn);
          return;
        }
        if (!turn.running) turn.markSending();
        _attempt = 0;
        _run(turn);
        return;
      }
    }
    await ensureLoaded(refresh: true);
  }

  void _onStreamError(ChatTurn turn, Object error) {
    _subscription = null;
    final failure = error is AssistantStreamException
        ? error
        : const AssistantStreamException(AssistantStreamFailure.network);
    if (failure.retryable) {
      _reconnect(turn);
      return;
    }
    _detach();
    switch (failure.failure) {
      case AssistantStreamFailure.unauthorized:
        _fail(
          turn,
          TurnError(
            code: TurnError.signedOut,
            message: '로그인이 풀렸어요. 다시 로그인한 뒤 물어봐 주세요.',
            notCounted: turn.turnId == null,
          ),
        );
      case AssistantStreamFailure.notFound:
        onUnsupported?.call();
        _fail(
          turn,
          const TurnError(
            code: TurnError.unsupported,
            message: '지금은 AI 비서를 쓸 수 없어요.',
            canRetry: false,
          ),
        );
      default:
        _fail(
          turn,
          TurnError(
            code: failure.code ?? 'ASSISTANT_FAILED',
            message: failure.message?.trim().isNotEmpty == true
                ? failure.message!.trim()
                : failedText,
            notCounted: turn.turnId == null,
          ),
        );
    }
    _release(turn);
  }

  /// Ends [turn] short of its answer. One that was only to go on waits
  /// again.
  void _fail(ChatTurn turn, TurnError error) =>
      turn.resuming ? _waitAgain(turn, error.message) : turn.fail(error);

  void _onStreamDone(ChatTurn turn) {
    // Closed without saying how the answer ended: the connection broke.
    _subscription = null;
    _reconnect(turn);
  }

  void _reconnect(ChatTurn turn) {
    if (isClosed) return;
    if (turn.stopRequested) {
      _stopLocally(turn);
      return;
    }
    if (_attempt >= retryDelays.length) {
      _detach();
      _fail(
        turn,
        TurnError(
          code: TurnError.network,
          message: turn.resuming
              ? '연결이 불안정해 이어서 답하지 못했어요. 다시 눌러 주세요.'
              : turn.turnId == null
              ? '연결이 불안정해 질문을 보내지 못했어요.'
              : '연결이 끊겨 답을 다 받지 못했어요. 답은 계속 만들어지고 있어요.',
          notCounted: false,
        ),
      );
      _release(turn);
      return;
    }
    turn.markReconnecting();
    final delay = retryDelays[_attempt++];
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (!isClosed && active.value == turn) _run(turn);
    });
  }

  // ---------- Stopping ----------

  /// Stops the answer that is coming. What it showed so far stays.
  void stop() {
    final turn = active.value;
    if (turn == null || !turn.running || turn.stopRequested) return;
    turn.requestStop();
    if (turn.phase == TurnPhase.reconnecting) {
      if (turn.turnId != null) unawaited(_cancelOnServer(turn));
      _stopLocally(turn);
      return;
    }
    // Before the server named the turn, it is stopped once it does.
    if (turn.turnId != null) unawaited(_cancelOnServer(turn));
    _stopTimer?.cancel();
    _stopTimer = Timer(stopTimeout, () {
      if (!isClosed && active.value == turn && turn.stopRequested) {
        _stopLocally(turn);
      }
    });
  }

  Future<void> _cancelOnServer(ChatTurn turn) async {
    final turnId = turn.turnId;
    if (turnId == null) return;
    final result = await _guard(() => backend.cancel(turnId));
    if (isClosed || result is RequestSuccess) return;
    if (turn.running &&
        turn.stopRequested &&
        turn.phase != TurnPhase.finished) {
      turn.clearStopRequest();
      _stopTimer?.cancel();
      _toast('답을 멈추지 못했어요. 다시 눌러 주세요.');
    }
  }

  void _stopLocally(ChatTurn turn) {
    _detach();
    // Stopped before the server named it, or before it said that the answer
    // goes on: the history says whether the server took the question, so
    // that its answer stops there too instead of using up a question and
    // holding the next one back.
    final unsure = turn.turnId == null || turn.resuming;
    if (turn.resuming) {
      _waitAgain(turn, null);
    } else {
      turn.finish('CANCELLED');
      _release(turn);
    }
    if (unsure) unawaited(ensureLoaded(refresh: true));
  }

  // ---------- Ratings and buttons ----------

  /// Rates an answer UP, DOWN, or not at all.
  Future<void> rate(ChatTurn turn, String? feedback, {String? reason}) async {
    final turnId = turn.turnId;
    if (isClosed || turnId == null || !turn.canRate) return;
    final previous = turn.feedback;
    final attempt = (_ratings[turn] ?? 0) + 1;
    _ratings[turn] = attempt;
    _rating.add(turn);
    _justRated.add(turn);
    turn.setFeedback(feedback);
    final result = await _guard(
      () => backend.rate(turnId, feedback: feedback, reason: reason),
    );
    if (isClosed || _ratings[turn] != attempt) return;
    _rating.remove(turn);
    if (result is RequestFail) {
      turn.setFeedback(previous);
      _toast('평가를 보내지 못했어요. 잠시 후 다시 눌러 주세요.');
    }
  }

  /// Carries out a button the server keeps, once. [kind] and [target] name
  /// what a widget's button does, for the app to catch up on.
  Future<AssistantActionResult?> runAction(
    String actionId, {
    String? kind,
    String? target,
  }) async {
    final current = actions[actionId];
    if (isClosed ||
        current?.status == ActionStatus.running ||
        current?.status == ActionStatus.done) {
      return null;
    }
    actions[actionId] = const ActionState(ActionStatus.running);
    final result = await _guard(() => backend.runAction(actionId));
    if (isClosed) return null;
    switch (result) {
      case RequestSuccess(:final data):
        actions[actionId] = ActionState(
          data.done ? ActionStatus.done : ActionStatus.failed,
          data.message,
        );
        if (data.done) {
          final text = data.message;
          onEffect?.call(
            AssistantEffect(
              bookmarks:
                  kind == 'bookmark' ||
                  kind == 'unbookmark' ||
                  (kind == null && text.contains('북마크')),
              alerts:
                  kind == 'subscribe' ||
                  kind == 'unsubscribe' ||
                  (kind == null && text.contains('알림')),
              kind: kind,
              target: target,
            ),
          );
        }
        return data;
      case RequestFail():
        actions[actionId] = ActionState(
          ActionStatus.failed,
          _whyNotRun(result),
        );
        return null;
    }
  }

  // ---------- Answers that wait on the user ----------

  /// Tells the server what the user says, by [action], to the card in
  /// [slot] that [turn] waits on. The answer goes on after a yes, and ends
  /// with what the server says to a no.
  Future<void> settle(ChatTurn turn, int slot, ConfirmAction action) async {
    final card = turn.partAt(slot);
    if (isClosed || !turn.waiting || card is! ConfirmPart) return;
    final id = action.actionId;
    if (_buttonsOf(card)
        .any((other) => actions[other]?.status == ActionStatus.running)) {
      return;
    }
    final declines = action == card.cancel;
    if (busy && !declines) {
      _toast(busyButtonText);
      return;
    }
    // What went wrong the last time is no longer what counts.
    _forgetButtons(turn);
    actions[id] = const ActionState(ActionStatus.running);
    final result = await _guard(() => backend.runAction(id));
    if (isClosed) return;
    if (!turn.waiting || turn.partAt(slot) != card) {
      // Answered on another phone meanwhile.
      actions.remove(id);
      return;
    }
    switch (result) {
      case RequestSuccess(:final data) when !data.done:
        actions[id] = ActionState(ActionStatus.failed, data.message);
      case RequestSuccess(:final data):
        if (declines) {
          _forgetButtons(turn);
          turn.settle(slot, data.message);
        } else if (!data.resendsQuestion) {
          actions[id] = ActionState(ActionStatus.done, data.message);
        } else if (busy) {
          // Another question was asked meanwhile. The yes holds, and the
          // button has the answer go on once it is pressed again.
          actions[id] = const ActionState(ActionStatus.failed, busyButtonText);
        } else {
          _resume(turn);
        }
        unawaited(refreshStatus?.call(force: true));
      case RequestFail():
        actions[id] = ActionState(ActionStatus.failed, _whyNotRun(result));
    }
  }

  static String _whyNotRun(RequestFail fail) =>
      _missing(fail) ? '이 버튼은 더 이상 쓸 수 없어요.' : '처리하지 못했어요. 다시 눌러 주세요.';

  void _resume(ChatTurn turn) {
    turn.resume();
    if (turn == latest) {
      // Its answer gets the room one asked just now has.
      pinned.value = turn;
      if (!_signals.isClosed) _signals.add(AskedSignal(turn));
    }
    _attempt = 0;
    _run(turn);
  }

  /// The answer that was to go on did not: its card asks as before, with
  /// what went wrong.
  void _waitAgain(ChatTurn turn, String? message) {
    turn.waitAgain();
    for (final part in turn.parts.map((entry) => entry.value)) {
      if (part is! ConfirmPart || !part.holdsAnswer) continue;
      for (final id in _buttonsOf(part)) {
        if (!actions.containsKey(id)) continue;
        if (message == null) {
          actions.remove(id);
        } else {
          actions[id] = ActionState(ActionStatus.failed, message);
        }
      }
    }
    _release(turn);
  }

  /// The answer that waited goes on after a yes on another phone: it comes
  /// here too.
  void _followOn(ChatTurn turn) {
    _forgetButtons(turn);
    turn.goOn();
    _follow(turn);
  }

  static Iterable<String> _buttonsOf(ConfirmPart part) =>
      [...part.actions, ?part.cancel].map((action) => action.actionId);

  void _forgetButtons(ChatTurn turn) {
    for (final MapEntry(value: part) in turn.parts) {
      if (part is ConfirmPart && part.holdsAnswer) {
        _buttonsOf(part).forEach(actions.remove);
      }
    }
  }

  // ---------- Widgets ----------

  /// The user changed what a widget of [turn] holds: it is saved quietly,
  /// and shows on the user's other phones.
  void widgetEdited(ChatTurn turn, WidgetRuntime runtime) {
    final turnId = turn.turnId;
    final widgetId = runtime.document.id;
    if (isClosed || turnId == null || widgetId == null) return;
    final inputs = runtime.exportInputs();
    turn.widgetInputs[widgetId] = AssistantWidgetInputs(
      inputs: inputs,
      revision: turn.widgetInputs[widgetId]?.revision ?? 0,
    );
    _inputs.edited(turnId, widgetId, inputs);
  }

  void _widgetSaved(int turnId, String widgetId, int revision) {
    final turn = _turnById(turnId);
    final known = turn?.widgetInputs[widgetId];
    if (turn == null || known == null || revision <= known.revision) return;
    turn.widgetInputs[widgetId] = AssistantWidgetInputs(
      inputs: known.inputs,
      revision: revision,
    );
  }

  /// Takes in what the user put in a widget elsewhere, unless what this app
  /// has is as new, or the user changed it here and it is still to be saved.
  void _takeWidgetInputs(
    ChatTurn turn,
    String widgetId,
    AssistantWidgetInputs inputs,
  ) {
    final known = turn.widgetInputs[widgetId];
    if (known != null && inputs.revision <= known.revision) return;
    final turnId = turn.turnId;
    if (turnId != null && _inputs.pending(turnId, widgetId)) return;
    turn.widgetInputs[widgetId] = inputs;
    turn.runtimeOf(widgetId)?.importInputs(inputs.inputs);
  }

  ChatTurn? _turnById(int turnId) {
    for (final turn in turns) {
      if (turn.turnId == turnId) return turn;
    }
    return null;
  }

  // ---------- Other phones ----------

  /// How many chat screens are open on this conversation.
  int _viewers = 0;
  StreamSubscription<AssistantLiveEvent>? _live;
  Timer? _liveTimer;
  int _liveAttempt = 0;
  int _liveGeneration = 0;

  /// The server has no live events, or would not take this account: tried
  /// again when the chat opens next.
  bool _liveRefused = false;

  /// Turns whose answers are written elsewhere, to follow once the one
  /// coming now has ended, oldest first.
  final _queued = <ChatTurn>[];

  void _listen() {
    if (isClosed ||
        _viewers == 0 ||
        _pausedAt != null ||
        _liveRefused ||
        _live != null ||
        _liveTimer != null) {
      return;
    }
    final generation = ++_liveGeneration;
    final Stream<AssistantLiveEvent> stream;
    try {
      stream = backend.events();
    } catch (_) {
      _liveRefused = true;
      return;
    }
    _live = stream.listen(
      (event) {
        if (generation == _liveGeneration) _onLive(event);
      },
      onError: (Object error) {
        if (generation == _liveGeneration) _onLiveBroken(error);
      },
      onDone: () {
        if (generation == _liveGeneration) _onLiveBroken(null);
      },
      cancelOnError: true,
    );
  }

  void _stopListening() {
    _liveGeneration++;
    _liveTimer?.cancel();
    _liveTimer = null;
    unawaited(_live?.cancel());
    _live = null;
  }

  void _onLiveBroken(Object? error) {
    _live = null;
    if (isClosed || _viewers == 0) return;
    if (error is AssistantStreamException && !error.retryable) {
      _liveRefused = true;
      return;
    }
    // Closed as it does now and then, or broken: joined again, and what
    // happened meanwhile comes with the history then.
    final delay =
        liveRetryDelays[min(_liveAttempt, liveRetryDelays.length - 1)];
    _liveAttempt++;
    _liveTimer = Timer(delay, () {
      _liveTimer = null;
      _listen();
    });
  }

  void _onLive(AssistantLiveEvent event) {
    switch (event) {
      case LiveHello(:final runningTurnId):
        _liveAttempt = 0;
        unawaited(_catchUp(running: runningTurnId));
      case LiveTurn(:final item):
        _onArrived(item);
      case LiveHistoryChanged():
        _changes++;
        unawaited(_catchUp());
      case LiveWidgetInputs(
        :final turnId,
        :final widgetId,
        :final inputs,
        deviceId: final from,
      ):
        final turn = _turnById(turnId);
        // A turn not shown yet brings what was put in with the history.
        if (turn == null) return;
        if (from == deviceId) {
          _widgetSaved(turnId, widgetId, inputs.revision);
        } else {
          _takeWidgetInputs(turn, widgetId, inputs);
        }
    }
  }

  /// Joined the live events: what happened while not joined shows, and an
  /// answer being written elsewhere, [running], is followed.
  Future<void> _catchUp({int? running}) async {
    final loading = _loading;
    if (loading != null) await loading;
    if (isClosed) return;
    await ensureLoaded(refresh: true);
    // One further back than the page that waited here, and goes on by now.
    if (isClosed || running == null) return;
    final turn = _turnById(running);
    if (turn != null && turn.waiting) _followOn(turn);
  }

  /// A question was asked, here or on another phone, or the answer to an
  /// earlier one goes on after a yes.
  void _onArrived(AssistantHistoryItem item) {
    if (isClosed) return;
    for (final turn in turns) {
      if (turn.clientMessageId == item.clientMessageId ||
          turn.turnId == item.turnId) {
        if (turn.waiting) _followOn(turn);
        return;
      }
    }
    // Older than what shows: the history has it.
    final newest = latest?.turnId;
    if (newest != null && item.turnId < newest) return;
    final turn = ChatTurn(
      clientMessageId: item.clientMessageId,
      userText: item.userText,
      turnId: item.turnId,
      screen: item.screen,
      ref: item.ref,
      createdAt: item.createdAt?.toLocal(),
      live: true,
      phase: TurnPhase.streaming,
    );
    recent.add(turn);
    if (!_signals.isClosed) _signals.add(ArrivedSignal(turn));
    _follow(turn);
  }

  // ---------- App lifecycle ----------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _pausedAt ??= DateTime.now();
        // What the user just put in a widget goes before the app sleeps;
        // what happens elsewhere meanwhile comes with the history on return.
        _inputs.flush();
        _stopListening();
      case AppLifecycleState.resumed:
        final pausedAt = _pausedAt;
        _pausedAt = null;
        _listen();
        final turn = active.value;
        if (isClosed || turn == null || !turn.running) return;
        // The system may have closed the connection meanwhile, without
        // saying so: join the answer again, from what it has so far.
        final away = pausedAt == null
            ? Duration.zero
            : DateTime.now().difference(pausedAt);
        if (turn.phase == TurnPhase.reconnecting ||
            away > const Duration(seconds: 2)) {
          _attempt = 0;
          _run(turn);
        }
      default:
        break;
    }
  }
}
