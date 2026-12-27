// ignore_for_file: invalid_annotation_target

// To parse this JSON data, do
//
//     final event = eventFromJson(jsonString);

import 'dart:convert';

import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'event.freezed.dart';
part 'event.g.dart';

Event eventFromJson(String str) => Event.fromJson(json.decode(str));

String eventToJson(Event data) => json.encode(data.toJson());

@freezed
abstract class Event with _$Event {
  const factory Event({
    required int id,
    @Default("?") String title,
    @JsonKey(fromJson: parseEventTimestamp) DateTime? startAt,
    @JsonKey(fromJson: parseEventTimestamp) DateTime? endAt,
    @JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentStartAt,
    @JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentEndAt,
    @Default("") String uri,
    @Default("") String thumbnail,

    /// The code of the event's type in the server's list
    /// (EventTypeCatalogService). A server without the list sends only
    /// `eventType`, one of the built-in types.
    @JsonKey(readValue: _readEventTypeCode)
    @Default('ETC')
    String eventTypeCode,

    /// The type's name as the server sends it with the event.
    @JsonKey(readValue: _readEventTypeName) String? eventTypeName,

    /// The built-in type the server shows older app versions for this type
    /// (`eventType`), which its `types` filter also matches. Siri's fixed
    /// list of types uses it for a type that list does not have.
    @JsonKey(name: 'eventType', readValue: _readLegacyEventType)
    String? legacyEventType,
    @Default(Host(id: 0)) Host host,
    @Default(false) bool isBookmarked,
  }) = _Event;

  factory Event.fromJson(Map<String, dynamic> json) => _$EventFromJson(json);
}

/// The exact type code: `eventTypeCode`, else the `eventType` older servers
/// send and older app versions kept in their caches.
Object? _readEventTypeCode(Map<dynamic, dynamic> json, String key) {
  for (final value in [json[key], json['eventType']]) {
    if (value is String && value.isNotEmpty) return value;
  }
  return null;
}

Object? _readEventTypeName(Map<dynamic, dynamic> json, String key) {
  final value = json[key];
  return value is String && value.trim().isNotEmpty ? value.trim() : null;
}

Object? _readLegacyEventType(Map<dynamic, dynamic> json, String key) {
  final value = json[key];
  return value is String && value.isNotEmpty ? value : null;
}

extension EventSchedule on Event {
  /// 공모전·서포터즈처럼 행사 기간 없이 모집 기간만 있는 행사는
  /// [Event.startAt]이 null이다. 서버는 이때 [Event.endAt]도 받지 않는다.
  bool get hasEventPeriod => startAt != null;

  /// 행사가 끝나는 시점. 행사 기간이 없는 행사는 모집 마감에 끝난다.
  /// 서버의 행사 상태 계산(Event.isFinished)과 같은 필드를 쓴다. 화면은 이
  /// 값을 한국 날짜 단위로 비교하므로, 서버보다 늦게(다음 날부터) 종료로 본다.
  DateTime? get finishesAt =>
      hasEventPeriod ? endAt ?? startAt : recruitmentEndAt;

  /// 모집이 끝난 행사인지. 모집 마감이 없으면 행사가 시작할 때까지 모집하는
  /// 것으로 본다. 서버가 모집 기간으로 행사를 거를 때와 같은 기준이다.
  bool isClosed({DateTime? now}) {
    final closesAt = recruitmentEndAt ?? startAt;
    return closesAt != null && hasDeadlinePassed(closesAt, now: now);
  }
}
