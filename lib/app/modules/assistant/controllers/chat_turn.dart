import 'dart:collection';

import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:flutter/foundation.dart';

/// Where a question and its answer are.
enum TurnPhase {
  /// Asked, and the answer has not started yet.
  sending,

  /// The answer is coming.
  streaming,

  /// The connection broke, and the answer is being joined again.
  reconnecting,

  /// The answer ended, as [ChatTurn.outcome] says how.
  finished,

  /// The question was not taken, or its answer could not be followed.
  failed,
}

/// Why a turn stopped short, in words for the user.
class TurnError {
  const TurnError({
    required this.code,
    required this.message,
    this.retryAfterSeconds,
    this.canRetry = true,
    this.notCounted = true,
  });

  /// The connection broke and joining again kept failing.
  static const network = 'NETWORK';

  /// The account signed out, or its sign-in expired.
  static const signedOut = 'SIGNED_OUT';

  /// This server has no assistant.
  static const unsupported = 'UNSUPPORTED';

  final String code;
  final String message;
  final int? retryAfterSeconds;
  final bool canRetry;

  /// The question did not use up one of today's.
  final bool notCounted;

  bool get isDailyLimit => code == 'ASSISTANT_DAILY_LIMIT';
}

/// A question and its answer, as the chat shows them.
class ChatTurn extends ChangeNotifier {
  ChatTurn({
    required this._clientMessageId,
    required this.userText,
    this.turnId,
    this.screen,
    this.ref,
    DateTime? createdAt,
    this._live = false,
    this._phase = TurnPhase.sending,
    this.outcome,
    this.feedback,
  }) : createdAt = createdAt ?? DateTime.now();

  factory ChatTurn.fromHistory(AssistantHistoryItem item) {
    final running = item.status == 'RUNNING';
    final turn = ChatTurn(
      clientMessageId: item.clientMessageId,
      userText: item.userText,
      turnId: item.turnId,
      screen: item.screen,
      ref: item.ref,
      createdAt: item.createdAt?.toLocal(),
      phase: running ? TurnPhase.streaming : TurnPhase.finished,
      outcome: running ? null : item.status,
      feedback: item.feedback,
    );
    for (final (index, part) in item.parts.indexed) {
      turn._parts[index] = part;
    }
    turn.widgetInputs.addAll(item.widgetInputs);
    return turn;
  }

  String _clientMessageId;

  /// What the server knows this question by before it has a [turnId].
  String get clientMessageId => _clientMessageId;
  final String userText;
  int? turnId;
  final String? screen;
  final String? ref;
  DateTime createdAt;

  /// Asked or followed while the chat was open, so its answer grows in place
  /// instead of arriving whole.
  bool get live => _live;
  bool _live;

  final SplayTreeMap<int, TurnPart> _parts = SplayTreeMap();
  TurnPhase _phase;

  /// COMPLETED, FAILED, CANCELLED or INTERRUPTED, once [phase] is finished.
  String? outcome;
  String? feedback;
  TurnError? _error;
  String? _statusText;
  int _seq = 0;
  int _statusSeq = 0;
  int _contentSeq = 0;
  bool _stopRequested = false;
  bool _resuming = false;
  bool _touchedBookmarks = false;
  bool _disposed = false;

  /// What the server's tools changed while answering, for the app to catch
  /// up on.
  bool get touchedBookmarks => _touchedBookmarks;
  bool get touchedAlerts => _touchedAlerts;
  bool _touchedAlerts = false;

  /// The assistant saved or removed something it remembers about the user.
  bool get touchedMemory => _touchedMemory;
  bool _touchedMemory = false;

  TurnPhase get phase => _phase;
  TurnError? get error => _error;
  bool get stopRequested => _stopRequested;

  bool get running =>
      _phase == TurnPhase.sending ||
      _phase == TurnPhase.streaming ||
      _phase == TurnPhase.reconnecting;

  bool get stopped => _phase == TurnPhase.finished && outcome == 'CANCELLED';

  /// The answer waits on what the user says to a card in it.
  bool get waiting =>
      _phase == TurnPhase.finished &&
      _parts.values.any((part) => part.holdsAnswer);

  /// The user said yes, and the answer is asked to go on. The card stays
  /// until it does.
  bool get resuming => _resuming;

  /// The parts in order, keyed by the stream's slot numbers.
  Iterable<MapEntry<int, TurnPart>> get parts => _parts.entries;

  /// The part in [slot], if any.
  TurnPart? partAt(int slot) => _parts[slot];

  /// The slot that is growing now, while text streams into it.
  int? get growingSlot {
    if (!running || _parts.isEmpty) return null;
    final last = _parts.lastKey()!;
    return _parts[last] is TextPart ? last : null;
  }

  bool get hasVisibleOutput => _parts.values.any(
    (part) => switch (part) {
      TextPart(:final text) => text.trim().isNotEmpty,
      NoticePart() || SuggestionsPart() => false,
      _ => true,
    },
  );

  /// What the user may want to ask next, at the end of the answer.
  List<AssistantSuggestion> get suggestions => [
    for (final part in _parts.values)
      if (part is SuggestionsPart) ...part.items,
  ];

  /// The items this answer's widgets show, by their refs, as the server
  /// filled them in.
  Map<String, Map<String, dynamic>> get entities => {
    for (final part in _parts.values)
      if (part is WidgetPart)
        for (final MapEntry(:key, :value)
            in (asJsonMap(part.widget?['entities']) ?? const {}).entries)
          if (asJsonMap(value) case final data?) key: data,
  };

  /// The plain text of the answer, for copying.
  String get answerText => [
    for (final part in _parts.values)
      switch (part) {
        TextPart(:final text) => text.trim(),
        WidgetPart(:final fallbackText) => fallbackText.trim(),
        ConfirmPart(:final text) => text.trim(),
        NoticePart() || SuggestionsPart() => '',
      },
  ].where((text) => text.isNotEmpty).join('\n\n');

  /// What the assistant is busy with, while nothing new shows for it.
  String? get activity {
    if (!running) return null;
    if (_phase == TurnPhase.reconnecting) return '다시 연결하고 있어요';
    if (_stopRequested) return '멈추고 있어요';
    if (_statusSeq > _contentSeq || !hasVisibleOutput) {
      return _statusText ?? '생각하고 있어요';
    }
    return null;
  }

  /// The question did not use up one of today's: it was not taken, or its
  /// answer ended before showing anything.
  bool get notCounted {
    if (_phase == TurnPhase.failed) return _error?.notCounted ?? false;
    return _phase == TurnPhase.finished &&
        outcome != 'COMPLETED' &&
        !hasVisibleOutput;
  }

  /// Can be rated: the answer ended and the server keeps it.
  bool get canRate =>
      turnId != null &&
      _phase == TurnPhase.finished &&
      hasVisibleOutput &&
      !waiting;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void applySnapshot({
    required int turnId,
    required DateTime? createdAt,
    required String? statusText,
    required Map<int, TurnPart> parts,
  }) {
    this.turnId = turnId;
    if (createdAt != null) this.createdAt = createdAt.toLocal();
    if (_resuming) _startOver();
    _replaceParts(parts);
    _statusText = statusText;
    // What was busy before joining again is not known to come after the
    // text, so it shows only while there is nothing else.
    _statusSeq = ++_seq;
    _contentSeq = hasVisibleOutput ? ++_seq : 0;
    if (_phase != TurnPhase.finished) _phase = TurnPhase.streaming;
    _error = null;
    _changed();
  }

  /// Puts [parts] in place of all the parts. What the screen kept for a
  /// slot stays only while the same kind of part is in it: the stream gives
  /// a part of its own to a line break that the history leaves out, so a
  /// part can move to another slot.
  void _replaceParts(Map<int, TurnPart> parts) {
    final before = Map.of(_parts);
    _parts
      ..clear()
      ..addAll(parts);
    partState.removeWhere((slot, _) {
      final now = _parts[slot];
      return now == null || now.runtimeType != before[slot]?.runtimeType;
    });
  }

  void setStatus(String text) {
    _statusText = text;
    _statusSeq = ++_seq;
    _noteChanges(text);
    if (_phase == TurnPhase.sending) _phase = TurnPhase.streaming;
    _changed();
  }

  /// What a step says it changes. The server names its steps only in
  /// words, so any step about bookmarks or alerts counts unless it only
  /// looks: worded anew, it still has the lists read again, and reading them
  /// once too often costs little. What the assistant keeps in mind goes by
  /// the exact words, as a note under the answer shows for it.
  void _noteChanges(String text) {
    final looks = _looks.hasMatch(text);
    if (!looks && text.contains('북마크')) _touchedBookmarks = true;
    if (!looks && (text.contains('알림') || text.contains('구독'))) {
      _touchedAlerts = true;
    }
    if (text.contains('기억해 두고') || text.contains('기억을 지우')) {
      _touchedMemory = true;
    }
  }

  static final _looks = RegExp('확인|찾|살펴|보고 있');

  void appendText(int slot, String text) {
    final current = _parts[slot];
    _parts[slot] = TextPart(current is TextPart ? current.text + text : text);
    _contentSeq = ++_seq;
    if (_phase == TurnPhase.sending) _phase = TurnPhase.streaming;
    _changed();
  }

  void replaceText(int slot, String text) {
    _parts[slot] = TextPart(text);
    _contentSeq = ++_seq;
    _changed();
  }

  void setPart(int slot, TurnPart part) {
    _parts[slot] = part;
    if (part is! NoticePart && part is! SuggestionsPart) _contentSeq = ++_seq;
    if (_phase == TurnPhase.sending) _phase = TurnPhase.streaming;
    _changed();
  }

  void markSending() {
    _phase = TurnPhase.sending;
    _error = null;
    _changed();
  }

  void markReconnecting() {
    _phase = TurnPhase.reconnecting;
    _changed();
  }

  void requestStop() {
    _stopRequested = true;
    _changed();
  }

  void clearStopRequest() {
    if (!_stopRequested) return;
    _stopRequested = false;
    _changed();
  }

  void finish(String status) {
    _phase = TurnPhase.finished;
    outcome = status;
    _stopRequested = false;
    _resuming = false;
    _error = null;
    _changed();
  }

  void fail(TurnError error) {
    _phase = TurnPhase.failed;
    _error = error;
    _stopRequested = false;
    _resuming = false;
    _changed();
  }

  /// Asks again under a new id, for a question the server turned down: the
  /// old id would only replay the refusal.
  void renew(String clientMessageId) {
    _clientMessageId = clientMessageId;
    turnId = null;
    _parts.clear();
    partState.clear();
    widgetInputs.clear();
    shown.retainWhere((key) => key == 'question');
    _statusText = null;
    _statusSeq = 0;
    _contentSeq = 0;
    outcome = null;
    markSending();
  }

  /// The user said yes to the card this answer waits on: it is asked to go
  /// on, and what shows stays until it does.
  void resume() {
    _resuming = true;
    outcome = null;
    markSending();
  }

  /// The answer did not go on after all, and waits as it did.
  void waitAgain() => finish('COMPLETED');

  /// The answer that waited goes on, on another phone or before this app
  /// heard of it: what it says now takes the place of the card.
  void goOn() {
    _startOver();
    _parts.clear();
    _statusText = null;
    _statusSeq = 0;
    _contentSeq = 0;
    _phase = TurnPhase.streaming;
    _error = null;
    _changed();
  }

  /// The answer begins anew below its question, which stays where it is.
  void _startOver() {
    _resuming = false;
    _live = true;
    outcome = null;
    partState.clear();
    shown
      ..clear()
      ..add('question');
  }

  /// Puts what the server said to the user's no in place of the card in
  /// [slot], as it keeps it.
  void settle(int slot, String text) {
    _parts[slot] = TextPart(text);
    partState.remove(slot);
    _changed();
  }

  void setFeedback(String? value) {
    feedback = value;
    _changed();
  }

  /// Takes in what the server's history says of a turn this app had lost
  /// track of.
  void absorb(AssistantHistoryItem item) {
    turnId = item.turnId;
    _replaceParts({
      for (final (index, part) in item.parts.indexed) index: part,
    });
    feedback = item.feedback;
    if (item.status == 'RUNNING') {
      _phase = TurnPhase.streaming;
      outcome = null;
    } else {
      _phase = TurnPhase.finished;
      outcome = item.status;
    }
    _error = null;
    _changed();
  }

  /// Per-part state kept for as long as the chat is: a widget's inputs, a
  /// quiz's answers, an action's result. It outlives the part scrolling out
  /// of view.
  final Map<int, Object> partState = {};

  /// What has already made its entrance on the screen, so that it does not
  /// arrive again when it scrolls back into view.
  final Set<Object> shown = {};

  /// What the user put in the answer's widgets, by widget id: as the server
  /// keeps it, or as changed here and not kept yet. A widget takes it in
  /// when it is drawn.
  final Map<String, AssistantWidgetInputs> widgetInputs = {};

  /// The widget [widgetId] as drawn, if it has been.
  WidgetRuntime? runtimeOf(String widgetId) {
    for (final state in partState.values) {
      if (state is WidgetRuntime && state.document.id == widgetId) return state;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
