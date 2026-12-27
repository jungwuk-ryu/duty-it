import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/day_span.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'search_filter.freezed.dart';
part 'search_filter.g.dart';

enum RecruitmentFilter {
  all('전체'),

  /// Saved under the name of the choice it replaced, "신청 가능", so that whoever
  /// made that one keeps the closest to it.
  @JsonValue('open')
  withoutClosed('마감 제외'),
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

  bool get withoutClosed => recruitment == RecruitmentFilter.withoutClosed;

  /// An event that has ended has closed as well.
  bool get includeFinished => showEnded && !withoutClosed;

  /// When events are to be held.
  DaySpan get eventPeriod => (from: eventDateFrom, to: eventDateTo);

  /// When they are to take applications, while that is what is asked for.
  DaySpan get recruitmentPeriod => recruitment == RecruitmentFilter.dateRange
      ? (from: recruitmentDateFrom, to: recruitmentDateTo)
      : DaySpanWords.anyDay;

  /// Without a period for applications that has no day yet, and without the
  /// days left over from one that is not asked for.
  SearchFilter get settled {
    final period = recruitmentPeriod;
    return copyWith(
      recruitment: recruitment == RecruitmentFilter.dateRange && period.isAnyDay
          ? RecruitmentFilter.all
          : recruitment,
      recruitmentDateFrom: period.from,
      recruitmentDateTo: period.to,
    );
  }

  /// Without the events that take no more applications, or with them again. A
  /// period picked for applications gives way, since only one of the two can be
  /// asked for.
  SearchFilter togglingClosed() => copyWith(
    recruitment: withoutClosed
        ? RecruitmentFilter.all
        : RecruitmentFilter.withoutClosed,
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
