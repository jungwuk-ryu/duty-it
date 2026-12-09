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
    @Default(<String>{}) Set<String> categories,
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

  factory SearchFilter.fromJson(Map<String, Object?> json) =>
      _$SearchFilterFromJson(json);
}
