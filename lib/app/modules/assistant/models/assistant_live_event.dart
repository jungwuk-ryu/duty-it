import 'dart:convert';

import 'package:duty_it/app/modules/assistant/data/sse_decoder.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';

/// What the server tells each phone that has the chat open, as it happens
/// in the user's conversation, on this phone or another.
sealed class AssistantLiveEvent {
  const AssistantLiveEvent();

  /// An event from the server, or null for one this app does not know or
  /// cannot read: a newer server may tell more.
  static AssistantLiveEvent? fromSse(SseMessage message) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message.data);
    } on FormatException {
      return null;
    }
    final json = asJsonMap(decoded);
    if (json == null) return null;
    switch (message.event) {
      case 'hello':
        return LiveHello(
          latestTurnId: asInt(json['latestTurnId']),
          runningTurnId: asInt(json['runningTurnId']),
        );
      case 'turn':
        if (asText(json['clientMessageId']) == null) return null;
        final item = AssistantHistoryItem.fromJson({
          ...json,
          'status': asText(json['status']) ?? 'RUNNING',
        });
        return item == null ? null : LiveTurn(item);
      case 'history_changed':
        return const LiveHistoryChanged();
      case 'widget_inputs':
        final turnId = asInt(json['turnId']);
        final widgetId = asText(json['widgetId']);
        final inputs = AssistantWidgetInputs.fromJson(json);
        if (turnId == null || widgetId == null || inputs == null) return null;
        return LiveWidgetInputs(
          turnId: turnId,
          widgetId: widgetId,
          inputs: inputs,
          deviceId: asText(json['deviceId']),
        );
      default:
        return null;
    }
  }
}

/// First on every connection. What happened before it is in the history.
final class LiveHello extends AssistantLiveEvent {
  const LiveHello({this.latestTurnId, this.runningTurnId});

  final int? latestTurnId;

  /// The question being answered now, if any.
  final int? runningTurnId;
}

/// A question was asked, or the answer to an earlier one that waited on the
/// user goes on, here or on another phone: the answer can be followed.
final class LiveTurn extends AssistantLiveEvent {
  const LiveTurn(this.item);

  /// The question as the history would have it, without parts yet.
  final AssistantHistoryItem item;
}

/// What the server keeps of the conversation changed: it was cleared, or an
/// answer that waited on the user ended. What is shown no longer holds.
final class LiveHistoryChanged extends AssistantLiveEvent {
  const LiveHistoryChanged();
}

/// What the user put in a widget changed.
final class LiveWidgetInputs extends AssistantLiveEvent {
  const LiveWidgetInputs({
    required this.turnId,
    required this.widgetId,
    required this.inputs,
    this.deviceId,
  });

  final int turnId;
  final String widgetId;
  final AssistantWidgetInputs inputs;

  /// The app run that put it in, as it named itself.
  final String? deviceId;
}
