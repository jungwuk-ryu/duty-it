import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_stream_client.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_live_event.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';

/// What the assistant asks of the server, in one place so that the chat can
/// be tried without one.
abstract interface class AssistantBackend {
  Future<RequestResult<AssistantStatus>> status({String? screen, String? ref});

  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  });

  /// Has the server forget the conversation. What it remembers about the
  /// user stays.
  Future<RequestResult<bool>> clearHistory();

  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  });

  Stream<AssistantStreamEvent> follow(int turnId);

  Future<RequestResult<bool>> cancel(int turnId);

  Future<RequestResult<bool>> rate(
    int turnId, {
    required String? feedback,
    String? reason,
  });

  Future<RequestResult<AssistantActionResult>> runAction(String actionId);

  /// Keeps what the user put in a widget of an answer, in place of what was
  /// kept, and gives the revision the server keeps it at. [deviceId] tells
  /// the user's other phones that it came from here.
  Future<RequestResult<int>> saveWidgetInputs(
    int turnId,
    String widgetId, {
    required Map<String, Object?> inputs,
    String? deviceId,
  });

  /// What happens in the user's conversation from now on, on any phone.
  Stream<AssistantLiveEvent> events();

  Future<RequestResult<AssistantMemories>> memories();

  Future<RequestResult<AssistantMemory>> addMemory({
    required String category,
    required String content,
  });

  Future<RequestResult<AssistantMemory>> updateMemory(
    int memoryId, {
    String? category,
    String? content,
  });

  Future<RequestResult<bool>> deleteMemory(int memoryId);

  Future<RequestResult<bool>> deleteAllMemories();

  Future<RequestResult<bool>> setMemoryEnabled(bool enabled);

  /// Lets the assistant read the user's roster, or no more.
  Future<RequestResult<bool>> setDutyAccess(bool allowed);
}

/// The assistant on this app's server.
class ApiAssistantBackend implements AssistantBackend {
  ApiAssistantBackend(this._api, this._streams);

  factory ApiAssistantBackend.of(ApiClient api) => ApiAssistantBackend(
    api,
    AssistantStreamClient(
      baseUrl: api.serverBaseUrl ?? '',
      userAgent: api.buildUserAgent(),
      token: api.accessToken,
    ),
  );

  final ApiClient _api;
  final AssistantStreamClient _streams;

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) => _api.getAssistantStatus(screen: screen, ref: ref);

  @override
  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  }) => _api.getAssistantHistory(before: before, size: size);

  @override
  Future<RequestResult<bool>> clearHistory() => _api.clearAssistantHistory();

  @override
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) => _streams.ask(
    clientMessageId: clientMessageId,
    text: text,
    screen: screen,
    ref: ref,
  );

  @override
  Stream<AssistantStreamEvent> follow(int turnId) => _streams.follow(turnId);

  @override
  Future<RequestResult<bool>> cancel(int turnId) =>
      _api.cancelAssistantTurn(turnId);

  @override
  Future<RequestResult<bool>> rate(
    int turnId, {
    required String? feedback,
    String? reason,
  }) => _api.setAssistantFeedback(turnId, feedback: feedback, reason: reason);

  @override
  Future<RequestResult<AssistantActionResult>> runAction(String actionId) =>
      _api.runAssistantAction(actionId);

  @override
  Future<RequestResult<int>> saveWidgetInputs(
    int turnId,
    String widgetId, {
    required Map<String, Object?> inputs,
    String? deviceId,
  }) => _api.saveAssistantWidgetInputs(
    turnId,
    widgetId,
    inputs: inputs,
    deviceId: deviceId,
  );

  @override
  Stream<AssistantLiveEvent> events() => _streams.events();

  @override
  Future<RequestResult<AssistantMemories>> memories() =>
      _api.getAssistantMemories();

  @override
  Future<RequestResult<AssistantMemory>> addMemory({
    required String category,
    required String content,
  }) => _api.addAssistantMemory(category: category, content: content);

  @override
  Future<RequestResult<AssistantMemory>> updateMemory(
    int memoryId, {
    String? category,
    String? content,
  }) => _api.updateAssistantMemory(
    memoryId,
    category: category,
    content: content,
  );

  @override
  Future<RequestResult<bool>> deleteMemory(int memoryId) =>
      _api.deleteAssistantMemory(memoryId);

  @override
  Future<RequestResult<bool>> deleteAllMemories() =>
      _api.deleteAllAssistantMemories();

  @override
  Future<RequestResult<bool>> setMemoryEnabled(bool enabled) =>
      _api.setAssistantMemoryEnabled(enabled);

  @override
  Future<RequestResult<bool>> setDutyAccess(bool allowed) =>
      _api.setAssistantDutyAccess(allowed);
}
