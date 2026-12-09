// ignore_for_file: invalid_annotation_target

// To parse this JSON data, do
//
//     final event = eventFromJson(jsonString);

import 'dart:convert';

import 'package:duty_it/app/core/enums/event_type.dart';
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
    @JsonKey(unknownEnumValue: EventType.ETC)
    @Default(EventType.ETC)
    EventType eventType,
    @Default(Host(id: 0)) Host host,
    @Default(false) bool isBookmarked,
  }) = _Event;

  factory Event.fromJson(Map<String, dynamic> json) => _$EventFromJson(json);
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
}
