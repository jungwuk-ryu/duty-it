import 'dart:convert';

import 'package:duty_it/app/modules/assistant/data/sse_decoder.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';

/// What an answer's stream says, event by event.
sealed class AssistantStreamEvent {
  const AssistantStreamEvent();

  /// An event from the server, or null for one this app does not know or
  /// cannot read.
  static AssistantStreamEvent? fromSse(SseMessage message) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message.data);
    } on FormatException {
      return null;
    }
    final json = asJsonMap(decoded);
    if (json == null) return null;
    final part = asInt(json['part']);
    switch (message.event) {
      case 'snapshot':
        final turnId = asInt(json['turnId']);
        if (turnId == null) return null;
        final parts = <int, TurnPart>{};
        for (final (index, raw) in asJsonList(json['parts']).indexed) {
          final parsed = TurnPart.fromJson(raw);
          if (parsed == null) continue;
          parts[asInt(asJsonMap(raw)?['part']) ?? index] = parsed;
        }
        return SnapshotEvent(
          turnId: turnId,
          clientMessageId: asText(json['clientMessageId']),
          createdAt: asDateTime(json['createdAt']),
          status: asText(json['status']) ?? 'RUNNING',
          statusText: asText(json['statusText']),
          parts: parts,
        );
      case 'status':
        final text = asText(json['text']);
        return text == null ? null : StatusEvent(text);
      case 'text_delta':
        final text = asText(json['text']);
        if (part == null || text == null) return null;
        return TextDeltaEvent(part, text);
      case 'text_replace':
        final text = asText(json['text']);
        if (part == null || text == null) return null;
        return TextReplaceEvent(part, text);
      case 'widget' || 'confirm' || 'notice' || 'suggestions':
        final parsed = TurnPart.fromJson({...json, 'type': message.event});
        if (part == null || parsed == null) return null;
        return PartEvent(part, parsed);
      case 'done':
        return DoneEvent(
          turnId: asInt(json['turnId']),
          status: asText(json['status']) ?? 'COMPLETED',
          quota: AssistantQuota.fromJson(json['quota']),
        );
      case 'error':
        return ErrorEvent(
          code: asText(json['code']) ?? 'ASSISTANT_FAILED',
          message: asText(json['message'])?.trim() ?? '',
          retryAfterSeconds: asInt(json['retryAfterSeconds']),
        );
      default:
        // A part of a newer kind, in its slot, as the text the server made
        // of it; skipped when it made none.
        final parsed = TurnPart.fromJson({...json, 'type': message.event});
        if (part == null || parsed == null) return null;
        return PartEvent(part, parsed);
    }
  }
}

/// What the answer looks like so far, first on every connection.
final class SnapshotEvent extends AssistantStreamEvent {
  const SnapshotEvent({
    required this.turnId,
    required this.clientMessageId,
    required this.createdAt,
    required this.status,
    required this.statusText,
    required this.parts,
  });

  final int turnId;
  final String? clientMessageId;
  final DateTime? createdAt;
  final String status;
  final String? statusText;

  /// By the stream's slot numbers, empty text slots included.
  final Map<int, TurnPart> parts;
}

/// Progress, such as "공고를 찾고 있어요", replacing the last.
final class StatusEvent extends AssistantStreamEvent {
  const StatusEvent(this.text);

  final String text;
}

final class TextDeltaEvent extends AssistantStreamEvent {
  const TextDeltaEvent(this.part, this.text);

  final int part;
  final String text;
}

final class TextReplaceEvent extends AssistantStreamEvent {
  const TextReplaceEvent(this.part, this.text);

  final int part;
  final String text;
}

/// A widget, a confirmation, a notice or what to ask next, in its slot.
final class PartEvent extends AssistantStreamEvent {
  const PartEvent(this.part, this.value);

  final int part;
  final TurnPart value;
}

final class DoneEvent extends AssistantStreamEvent {
  const DoneEvent({required this.turnId, required this.status, this.quota});

  final int? turnId;

  /// COMPLETED, FAILED, CANCELLED or INTERRUPTED.
  final String status;
  final AssistantQuota? quota;
}

/// The question could not be taken, or the answer cannot be followed.
final class ErrorEvent extends AssistantStreamEvent {
  const ErrorEvent({
    required this.code,
    required this.message,
    this.retryAfterSeconds,
  });

  final String code;
  final String message;
  final int? retryAfterSeconds;
}
