/// What the assistant server sends, read leniently: a field that is missing
/// or of another type falls back instead of failing the whole response, so a
/// newer server never breaks an older app.
library;

import 'dart:convert';

import 'package:duty_it/app/core/utils/event_time.dart';

Map<String, dynamic>? asJsonMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((k, v) => MapEntry(k.toString(), v));
  if (value is String && value.trimLeft().startsWith('{')) {
    try {
      return asJsonMap(jsonDecode(value));
    } on FormatException {
      return null;
    }
  }
  return null;
}

List<Object?> asJsonList(Object? value) {
  if (value is List) return value;
  if (value is String && value.trimLeft().startsWith('[')) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) return decoded;
    } on FormatException {
      return const [];
    }
  }
  return const [];
}

String? asText(Object? value) => switch (value) {
  String() => value,
  num() || bool() => value.toString(),
  _ => null,
};

int? asInt(Object? value) => switch (value) {
  int() => value,
  double() when value.isFinite => value.round(),
  String() => int.tryParse(value.trim()),
  _ => null,
};

bool? asBool(Object? value) => switch (value) {
  bool() => value,
  String() => switch (value.trim().toLowerCase()) {
    'true' => true,
    'false' => false,
    _ => null,
  },
  _ => null,
};

/// A time from the server. One without an offset is Korean wall time, as
/// the server keeps it, whatever the phone's own time zone.
DateTime? asDateTime(Object? value) {
  final text = asText(value)?.trim();
  if (text == null || text.isEmpty) return null;
  try {
    return parseEventTimestamp(text);
  } on FormatException {
    return null;
  }
}

class AssistantQuota {
  const AssistantQuota({
    required this.limit,
    required this.used,
    required this.remaining,
    this.resetsAt,
  });

  final int limit;
  final int used;
  final int remaining;
  final DateTime? resetsAt;

  static AssistantQuota? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    if (json == null) return null;
    final limit = asInt(json['limit']);
    if (limit == null) return null;
    final used = asInt(json['used']) ?? 0;
    return AssistantQuota(
      limit: limit,
      used: used,
      remaining: asInt(json['remaining']) ?? (limit - used).clamp(0, limit),
      resetsAt: asDateTime(json['resetsAt']),
    );
  }

  bool get exhausted => remaining <= 0;

  /// The same day with nothing left of it.
  AssistantQuota get usedUp => AssistantQuota(
    limit: limit,
    used: limit,
    remaining: 0,
    resetsAt: resetsAt,
  );
}

class AssistantSuggestion {
  const AssistantSuggestion({required this.label, required this.text});

  final String label;
  final String text;

  static AssistantSuggestion? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    final text = asText(json?['text'])?.trim();
    if (json == null || text == null || text.isEmpty) return null;
    final label = asText(json['label'])?.trim();
    return AssistantSuggestion(
      label: label == null || label.isEmpty ? text : label,
      text: text,
    );
  }
}

/// The assistant's state for the signed-in user.
class AssistantStatus {
  const AssistantStatus({
    required this.available,
    this.code,
    this.message,
    this.retryAfterSeconds,
    this.name = defaultName,
    this.quota,
    this.maxInputChars = defaultMaxInputChars,
    this.memoryEnabled = true,
    this.dutyAccess,
    this.runningTurnId,
    this.suggestions = const [],
  });

  static const defaultName = '듀잇 AI';
  static const defaultMaxInputChars = 2000;

  final bool available;
  final String? code;
  final String? message;
  final int? retryAfterSeconds;
  final String name;
  final AssistantQuota? quota;
  final int maxInputChars;
  final bool memoryEnabled;

  /// Whether the user lets the assistant read their roster. Null from a server
  /// that cannot read one yet.
  final bool? dutyAccess;
  final int? runningTurnId;
  final List<AssistantSuggestion> suggestions;

  /// Turned off on the server, rather than closed for a while: the app hides
  /// its way in.
  bool get switchedOff =>
      !available &&
      code == 'ASSISTANT_UNAVAILABLE' &&
      retryAfterSeconds == null;

  static AssistantStatus fromJson(Object? raw) {
    final json = asJsonMap(raw) ?? const {};
    final name = asText(json['name'])?.trim();
    return AssistantStatus(
      available: asBool(json['available']) ?? false,
      code: asText(json['code']),
      message: asText(json['message']),
      retryAfterSeconds: asInt(json['retryAfterSeconds']),
      name: name == null || name.isEmpty ? defaultName : name,
      quota: AssistantQuota.fromJson(json['quota']),
      maxInputChars:
          asInt(json['maxInputChars'])?.clamp(1, 20000) ?? defaultMaxInputChars,
      memoryEnabled: asBool(json['memoryEnabled']) ?? true,
      dutyAccess: asBool(json['dutyAccess']),
      runningTurnId: asInt(json['runningTurnId']),
      suggestions: [
        for (final item in asJsonList(json['suggestions']))
          ?AssistantSuggestion.fromJson(item),
      ],
    );
  }

  AssistantStatus copyWith({
    AssistantQuota? quota,
    bool? dutyAccess,
    int? runningTurnId,
  }) => AssistantStatus(
    available: available,
    code: code,
    message: message,
    retryAfterSeconds: retryAfterSeconds,
    name: name,
    quota: quota ?? this.quota,
    maxInputChars: maxInputChars,
    memoryEnabled: memoryEnabled,
    dutyAccess: dutyAccess ?? this.dutyAccess,
    runningTurnId: runningTurnId ?? this.runningTurnId,
    suggestions: suggestions,
  );
}

/// A piece of an answer.
sealed class TurnPart {
  const TurnPart();

  /// The answer waits on what the user says to this.
  bool get holdsAnswer => false;

  /// A part from history or a stream. One of a type from a newer server
  /// shows as the text the server made of it, as a widget this app cannot
  /// draw does, and is skipped when the server made none.
  static TurnPart? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    if (json == null) return null;
    return switch (asText(json['type'])) {
      'text' => TextPart(asText(json['text']) ?? ''),
      'widget' => () {
        final widget = asJsonMap(json['widget']);
        final fallback = asText(json['fallbackText']) ?? '';
        if (widget == null && fallback.isEmpty) return null;
        return WidgetPart(widget, fallback);
      }(),
      'confirm' => () {
        final text = asText(json['text']) ?? '';
        final actions = [
          for (final item in asJsonList(json['actions']))
            ?ConfirmAction.fromJson(item),
        ];
        // Nothing to say yes with: what it asks is only something to read.
        if (actions.isEmpty) return text.isEmpty ? null : TextPart(text);
        return ConfirmPart(
          text: text,
          actions: actions,
          cancel: ConfirmAction.fromJson(json['cancel']),
        );
      }(),
      'notice' => NoticePart(
        level: asText(json['level']) ?? 'info',
        code: asText(json['code']) ?? '',
        text: asText(json['text']) ?? '',
      ),
      'suggestions' => () {
        final items = [
          for (final item in asJsonList(json['items']))
            ?AssistantSuggestion.fromJson(item),
        ];
        return items.isEmpty ? null : SuggestionsPart(items);
      }(),
      _ => switch (asText(json['fallbackText'])?.trim()) {
        final text? when text.isNotEmpty => WidgetPart(null, text),
        _ => null,
      },
    };
  }
}

final class TextPart extends TurnPart {
  const TextPart(this.text);

  final String text;
}

final class WidgetPart extends TurnPart {
  const WidgetPart(this.widget, this.fallbackText);

  /// The validated widget, or null when only its text came through.
  final Map<String, dynamic>? widget;
  final String fallbackText;
}

final class ConfirmPart extends TurnPart {
  const ConfirmPart({required this.text, required this.actions, this.cancel});

  final String text;
  final List<ConfirmAction> actions;

  /// The button that says no, where the server has to hear of it too. Its
  /// answer waits on this part then: it goes on after a yes, and ends with
  /// what the server says to a no.
  final ConfirmAction? cancel;

  @override
  bool get holdsAnswer => cancel != null;
}

class ConfirmAction {
  const ConfirmAction({
    required this.label,
    required this.actionId,
    required this.style,
  });

  final String label;
  final String actionId;

  /// primary, secondary, ghost or danger.
  final String style;

  static final _actionId = RegExp(r'^[A-Za-z0-9_-]{8,40}$');

  static ConfirmAction? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    final id = asText(json?['actionId']);
    final label = asText(json?['label'])?.trim();
    if (id == null || !_actionId.hasMatch(id) || label == null) return null;
    return ConfirmAction(
      label: label.isEmpty ? '확인' : label,
      actionId: id,
      style: asText(json?['style']) ?? 'danger',
    );
  }
}

final class NoticePart extends TurnPart {
  const NoticePart({
    required this.level,
    required this.code,
    required this.text,
  });

  /// info, warning or error.
  final String level;
  final String code;
  final String text;
}

/// What the user may want to ask next, last in an answer.
final class SuggestionsPart extends TurnPart {
  const SuggestionsPart(this.items);

  final List<AssistantSuggestion> items;
}

/// A finished or running turn as the history keeps it.
class AssistantHistoryItem {
  const AssistantHistoryItem({
    required this.turnId,
    required this.clientMessageId,
    required this.userText,
    required this.status,
    required this.parts,
    this.screen,
    this.ref,
    this.feedback,
    this.createdAt,
    this.completedAt,
    this.widgetInputs = const {},
  });

  final int turnId;
  final String clientMessageId;
  final String userText;
  final String? screen;
  final String? ref;

  /// RUNNING, COMPLETED, FAILED, INTERRUPTED or CANCELLED.
  final String status;
  final List<TurnPart> parts;

  /// UP, DOWN or null.
  final String? feedback;
  final DateTime? createdAt;
  final DateTime? completedAt;

  /// What the user put in the answer's widgets, by widget id.
  final Map<String, AssistantWidgetInputs> widgetInputs;

  /// The answer waits on what the user says to a card in it.
  bool get waiting =>
      status == 'COMPLETED' && parts.any((part) => part.holdsAnswer);

  static AssistantHistoryItem? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    final turnId = asInt(json?['turnId']);
    if (json == null || turnId == null) return null;
    return AssistantHistoryItem(
      turnId: turnId,
      clientMessageId: asText(json['clientMessageId']) ?? 'turn-$turnId',
      userText: asText(json['userText']) ?? '',
      screen: asText(json['screen']),
      ref: asText(json['ref']),
      status: asText(json['status']) ?? 'COMPLETED',
      parts: [
        for (final part in asJsonList(json['parts'])) ?TurnPart.fromJson(part),
      ],
      feedback: asText(json['feedback']),
      createdAt: asDateTime(json['createdAt']),
      completedAt: asDateTime(json['completedAt']),
      widgetInputs: AssistantWidgetInputs.byWidget(json['widgetInputs']),
    );
  }
}

/// What the user put in one of an answer's widgets, as the server keeps it:
/// `{"state": {...}, "quizzes": {path: {"answers", "index", "finished"}}}`.
class AssistantWidgetInputs {
  const AssistantWidgetInputs({required this.inputs, required this.revision});

  final Map<String, dynamic> inputs;

  /// Goes up by one each time the server keeps a change: of two, the higher
  /// is the newer. What was put in here and not kept yet has the revision it
  /// was put in over.
  final int revision;

  static AssistantWidgetInputs? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    final inputs = asJsonMap(json?['inputs']);
    if (inputs == null) return null;
    return AssistantWidgetInputs(
      inputs: inputs,
      revision: asInt(json?['revision']) ?? 0,
    );
  }

  /// [raw] by widget id, leaving out what cannot be read.
  static Map<String, AssistantWidgetInputs> byWidget(Object? raw) => {
    for (final MapEntry(:key, :value) in (asJsonMap(raw) ?? const {}).entries)
      if (fromJson(value) case final inputs?) key: inputs,
  };
}

class AssistantHistoryPage {
  const AssistantHistoryPage({
    required this.items,
    required this.hasMore,
    this.nextBefore,
  });

  /// Oldest first.
  final List<AssistantHistoryItem> items;
  final bool hasMore;
  final int? nextBefore;

  static AssistantHistoryPage fromJson(Object? raw) {
    final json = asJsonMap(raw) ?? const {};
    final items = [
      for (final item in asJsonList(json['items']))
        ?AssistantHistoryItem.fromJson(item),
    ];
    final nextBefore = asInt(json['nextBefore']);
    return AssistantHistoryPage(
      items: items,
      hasMore: (asBool(json['hasMore']) ?? false) && nextBefore != null,
      nextBefore: nextBefore,
    );
  }
}

/// What a memory is about.
enum MemoryCategory {
  profile('PROFILE', '나에 대해'),
  preference('PREFERENCE', '선호'),
  goal('GOAL', '목표'),
  situation('SITUATION', '진행 중인 일'),
  instruction('INSTRUCTION', '답변 방식');

  const MemoryCategory(this.code, this.label);

  final String code;
  final String label;

  static MemoryCategory? fromCode(String? code) {
    for (final category in values) {
      if (category.code == code) return category;
    }
    return null;
  }
}

class AssistantMemory {
  const AssistantMemory({
    required this.id,
    required this.category,
    required this.categoryLabel,
    required this.content,
    required this.source,
    this.createdAt,
    this.updatedAt,
  });

  final int id;

  /// The server's category code; an unknown one is kept and shown by label.
  final String category;
  final String categoryLabel;
  final String content;

  /// USER, AGENT or COMPACTION.
  final String source;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static AssistantMemory? fromJson(Object? raw) {
    final json = asJsonMap(raw);
    final id = asInt(json?['id']);
    final content = asText(json?['content']);
    if (json == null || id == null || content == null) return null;
    final category = asText(json['category']) ?? 'PROFILE';
    return AssistantMemory(
      id: id,
      category: category,
      categoryLabel:
          asText(json['categoryLabel']) ??
          MemoryCategory.fromCode(category)?.label ??
          '기타',
      content: content,
      source: asText(json['source']) ?? 'USER',
      createdAt: asDateTime(json['createdAt']),
      updatedAt: asDateTime(json['updatedAt']),
    );
  }

  AssistantMemory copyWith({String? content, String? source}) =>
      AssistantMemory(
        id: id,
        category: category,
        categoryLabel: categoryLabel,
        content: content ?? this.content,
        source: source ?? this.source,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
      );
}

class AssistantMemories {
  const AssistantMemories({
    required this.enabled,
    required this.limit,
    required this.items,
  });

  final bool enabled;
  final int limit;
  final List<AssistantMemory> items;

  static AssistantMemories fromJson(Object? raw) {
    final json = asJsonMap(raw) ?? const {};
    return AssistantMemories(
      enabled: asBool(json['enabled']) ?? true,
      limit: asInt(json['limit']) ?? 40,
      items: [
        for (final item in asJsonList(json['items']))
          ?AssistantMemory.fromJson(item),
      ],
    );
  }
}

class AssistantActionResult {
  const AssistantActionResult({
    required this.actionId,
    required this.done,
    required this.message,
    required this.alreadyHandled,
    this.resendsQuestion = false,
  });

  final String actionId;
  final bool done;
  final String message;
  final bool alreadyHandled;

  /// The question the button belongs to is to be sent once more, under the id
  /// it has: its answer goes on in its place.
  final bool resendsQuestion;

  static AssistantActionResult fromJson(Object? raw, String actionId) {
    final json = asJsonMap(raw) ?? const {};
    final done = asText(json['status']) == 'DONE';
    return AssistantActionResult(
      actionId: asText(json['actionId']) ?? actionId,
      done: done,
      message:
          asText(json['message'])?.trim().nullIfEmpty ??
          (done ? '처리했어요' : '처리하지 못했어요'),
      alreadyHandled: asBool(json['alreadyHandled']) ?? false,
      resendsQuestion: asBool(json['resendQuestion']) ?? false,
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
