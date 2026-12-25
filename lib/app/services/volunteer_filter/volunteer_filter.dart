import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:flutter/foundation.dart';

/// The volunteer feed's conditions. Left as they are, the feed shows every
/// open and upcoming program in the nursing-related categories.
class VolunteerFilter {
  const VolunteerFilter({
    this.eligibility = VolunteerEligibility.all,
    this.categories = const {},
    this.regions = const {},
    this.weekdays = const {},
    this.timeSlots = const {},
    this.online,
    this.includeUpcoming = true,
  });

  /// Only programs this person may join.
  final VolunteerEligibility eligibility;

  /// Empty for the nursing-related ones, [VolunteerCategory.defaultFeed].
  final Set<VolunteerCategory> categories;
  final Set<WorkRegion> regions;
  final Set<Weekday> weekdays;
  final Set<VolunteerTimeSlot> timeSlots;

  /// Online only, in person only, or either when null.
  final bool? online;

  /// Shows programs that open for applications later.
  final bool includeUpcoming;

  /// The categories the feed shows.
  Set<VolunteerCategory> get effectiveCategories =>
      categories.isEmpty ? VolunteerCategory.defaultFeed : categories;

  bool get hasChanges => this != const VolunteerFilter();

  VolunteerFilter copyWith({
    VolunteerEligibility? eligibility,
    Set<VolunteerCategory>? categories,
    Set<WorkRegion>? regions,
    Set<Weekday>? weekdays,
    Set<VolunteerTimeSlot>? timeSlots,
    bool? Function()? online,
    bool? includeUpcoming,
  }) => VolunteerFilter(
    eligibility: eligibility ?? this.eligibility,
    categories: categories ?? this.categories,
    regions: regions ?? this.regions,
    weekdays: weekdays ?? this.weekdays,
    timeSlots: timeSlots ?? this.timeSlots,
    online: online == null ? this.online : online(),
    includeUpcoming: includeUpcoming ?? this.includeUpcoming,
  );

  /// The same conditions in their plainest form: picking exactly the
  /// default categories is picking none.
  VolunteerFilter normalized() => VolunteerFilter(
    eligibility: eligibility,
    categories: setEquals(categories, VolunteerCategory.defaultFeed)
        ? const {}
        : categories,
    regions: regions.where((r) => r != WorkRegion.unknown).toSet(),
    weekdays: weekdays.length == Weekday.values.length ? const {} : weekdays,
    timeSlots: timeSlots.length == VolunteerTimeSlot.values.length
        ? const {}
        : timeSlots,
    online: online,
    includeUpcoming: includeUpcoming,
  );

  Map<String, Object?> toJson() => {
    'eligibility': eligibility.serverValue,
    'categories': [for (final c in categories) c.serverValue],
    'regions': [for (final r in regions) r.name],
    'weekdays': [for (final d in weekdays) d.serverValue],
    'timeSlots': [for (final s in timeSlots) s.serverValue],
    'online': online,
    'includeUpcoming': includeUpcoming,
  };

  factory VolunteerFilter.fromJson(Map<String, dynamic> json) =>
      VolunteerFilter(
        eligibility:
            VolunteerEligibility.tryParse(json['eligibility']) ??
            VolunteerEligibility.all,
        categories: {
          for (final value in json['categories'] as List? ?? const [])
            for (final category in VolunteerCategory.values)
              if (category.serverValue == value) category,
        },
        regions: {
          for (final value in json['regions'] as List? ?? const [])
            for (final region in WorkRegion.values)
              if (region.name == value) region,
        },
        weekdays: parseVolunteerList(
          json['weekdays'],
          Weekday.tryParse,
        ).toSet(),
        timeSlots: parseVolunteerList(
          json['timeSlots'],
          VolunteerTimeSlot.tryParse,
        ).toSet(),
        online: json['online'] as bool?,
        includeUpcoming: json['includeUpcoming'] as bool? ?? true,
      ).normalized();

  @override
  bool operator ==(Object other) =>
      other is VolunteerFilter &&
      other.eligibility == eligibility &&
      setEquals(other.categories, categories) &&
      setEquals(other.regions, regions) &&
      setEquals(other.weekdays, weekdays) &&
      setEquals(other.timeSlots, timeSlots) &&
      other.online == online &&
      other.includeUpcoming == includeUpcoming;

  @override
  int get hashCode => Object.hash(
    eligibility,
    Object.hashAllUnordered(categories),
    Object.hashAllUnordered(regions),
    Object.hashAllUnordered(weekdays),
    Object.hashAllUnordered(timeSlots),
    online,
    includeUpcoming,
  );
}
