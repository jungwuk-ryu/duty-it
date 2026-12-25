// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Event _$EventFromJson(Map<String, dynamic> json) => _Event(
  id: (json['id'] as num).toInt(),
  title: json['title'] as String? ?? "?",
  startAt: parseEventTimestamp(json['startAt'] as String?),
  endAt: parseEventTimestamp(json['endAt'] as String?),
  recruitmentStartAt: parseEventTimestamp(
    json['recruitmentStartAt'] as String?,
  ),
  recruitmentEndAt: parseEventTimestamp(json['recruitmentEndAt'] as String?),
  uri: json['uri'] as String? ?? "",
  thumbnail: json['thumbnail'] as String? ?? "",
  eventTypeCode: _readEventTypeCode(json, 'eventTypeCode') as String? ?? 'ETC',
  eventTypeName: _readEventTypeName(json, 'eventTypeName') as String?,
  legacyEventType: _readLegacyEventType(json, 'eventType') as String?,
  host: json['host'] == null
      ? const Host(id: 0)
      : Host.fromJson(json['host'] as Map<String, dynamic>),
  isBookmarked: json['isBookmarked'] as bool? ?? false,
);

Map<String, dynamic> _$EventToJson(_Event instance) => <String, dynamic>{
  'id': instance.id,
  'title': instance.title,
  'startAt': instance.startAt?.toIso8601String(),
  'endAt': instance.endAt?.toIso8601String(),
  'recruitmentStartAt': instance.recruitmentStartAt?.toIso8601String(),
  'recruitmentEndAt': instance.recruitmentEndAt?.toIso8601String(),
  'uri': instance.uri,
  'thumbnail': instance.thumbnail,
  'eventTypeCode': instance.eventTypeCode,
  'eventTypeName': instance.eventTypeName,
  'eventType': instance.legacyEventType,
  'host': instance.host.toJson(),
  'isBookmarked': instance.isBookmarked,
};
