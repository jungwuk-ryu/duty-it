// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'search_filter.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SearchFilter _$SearchFilterFromJson(Map<String, dynamic> json) =>
    _SearchFilter(
      typeCodes:
          (_readTypeCodes(json, 'typeCodes') as List<dynamic>?)
              ?.map((e) => e as String)
              .toSet() ??
          const <String>{},
      host: json['host'] == null
          ? null
          : Host.fromJson(json['host'] as Map<String, dynamic>),
      showEnded: json['showEnded'] as bool? ?? true,
      eventDateFrom: json['eventDateFrom'] == null
          ? null
          : DateTime.parse(json['eventDateFrom'] as String),
      eventDateTo: json['eventDateTo'] == null
          ? null
          : DateTime.parse(json['eventDateTo'] as String),
      recruitment:
          $enumDecodeNullable(
            _$RecruitmentFilterEnumMap,
            json['recruitment'],
            unknownValue: RecruitmentFilter.all,
          ) ??
          RecruitmentFilter.all,
      recruitmentDateFrom: json['recruitmentDateFrom'] == null
          ? null
          : DateTime.parse(json['recruitmentDateFrom'] as String),
      recruitmentDateTo: json['recruitmentDateTo'] == null
          ? null
          : DateTime.parse(json['recruitmentDateTo'] as String),
    );

Map<String, dynamic> _$SearchFilterToJson(_SearchFilter instance) =>
    <String, dynamic>{
      'typeCodes': instance.typeCodes.toList(),
      'host': instance.host?.toJson(),
      'showEnded': instance.showEnded,
      'eventDateFrom': instance.eventDateFrom?.toIso8601String(),
      'eventDateTo': instance.eventDateTo?.toIso8601String(),
      'recruitment': _$RecruitmentFilterEnumMap[instance.recruitment]!,
      'recruitmentDateFrom': instance.recruitmentDateFrom?.toIso8601String(),
      'recruitmentDateTo': instance.recruitmentDateTo?.toIso8601String(),
    };

const _$RecruitmentFilterEnumMap = {
  RecruitmentFilter.all: 'all',
  RecruitmentFilter.withoutClosed: 'open',
  RecruitmentFilter.dateRange: 'dateRange',
};
