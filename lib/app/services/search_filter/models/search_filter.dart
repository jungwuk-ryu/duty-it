import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'search_filter.freezed.dart';
part 'search_filter.g.dart';

enum RecruitmentFilter {
  all('전체'),
  open('신청 가능'),
  dateRange('기간 지정');

  const RecruitmentFilter(this.label);
  final String label;
}

@freezed
abstract class SearchFilter with _$SearchFilter {
  const SearchFilter._();

  const factory SearchFilter({
    /// The chosen event types, by their codes in the server's list.
    @JsonKey(readValue: _readTypeCodes)
    @Default(<String>{})
    Set<String> typeCodes,
    Host? host,
    @Default(true) bool showEnded,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    @JsonKey(unknownEnumValue: RecruitmentFilter.all)
    @Default(RecruitmentFilter.all)
    RecruitmentFilter recruitment,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) = _SearchFilter;

  bool get onlyRecruiting => recruitment == RecruitmentFilter.open;
  bool get includeFinished => showEnded && !onlyRecruiting;
  DateTime? get effectiveRecruitmentFrom =>
      recruitment == RecruitmentFilter.dateRange ? recruitmentDateFrom : null;
  DateTime? get effectiveRecruitmentTo =>
      recruitment == RecruitmentFilter.dateRange ? recruitmentDateTo : null;

  /// Kept to the events open for applications, or no longer. A period picked
  /// for that gives way, since only one of the two can be asked for.
  SearchFilter togglingOnlyRecruiting() => copyWith(
    recruitment: onlyRecruiting
        ? RecruitmentFilter.all
        : RecruitmentFilter.open,
    recruitmentDateFrom: null,
    recruitmentDateTo: null,
  );

  factory SearchFilter.fromJson(Map<String, Object?> json) =>
      _$SearchFilterFromJson(json);
}

/// The chosen type codes. Versions before the server's type list saved the
/// built-in types' names under `categories`; those become their codes.
Object? _readTypeCodes(Map<dynamic, dynamic> json, String key) {
  final codes = json[key];
  if (codes != null) return codes;
  final names = json['categories'];
  if (names is! List) return null;
  return [
    for (final name in names)
      if (name is String) ?EventType.byDisplayName(name)?.name,
  ];
}
