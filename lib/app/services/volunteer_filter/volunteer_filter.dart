import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:flutter/foundation.dart';

/// The volunteer feed's conditions. Left as they are, the feed shows every
/// open and upcoming program in the nursing-related categories.
class VolunteerFilter {
  const VolunteerFilter({
    this.eligibility = VolunteerEligibility.all,
    this.categories = const {},
    this.regions = const {},
    this.freeTime = const VolunteerFreeTime(),
    this.online,
    this.includeUpcoming = true,
  });

  /// Only programs this person may join.
  final VolunteerEligibility eligibility;

  /// Empty for the nursing-related ones, [VolunteerCategory.defaultFeed].
  final Set<VolunteerCategory> categories;
  final Set<WorkRegion> regions;

  /// Programs that run when the person is free.
  final VolunteerFreeTime freeTime;

  /// Online only, in person only, or either when null.
  final bool? online;

  /// Shows programs that open for applications later.
  final bool includeUpcoming;

  /// The categories the feed shows.
  Set<VolunteerCategory> get effectiveCategories =>
      categories.isEmpty ? VolunteerCategory.defaultFeed : categories;

  bool get hasChanges => this != const VolunteerFilter();

  /// Takes [category] in or out. The last one stays: the list is always about
  /// something.
  VolunteerFilter togglingCategory(VolunteerCategory category) {
    final shown = effectiveCategories;
    final next = shown.contains(category)
        ? shown.difference({category})
        : {...shown, category};
    return next.isEmpty ? this : copyWith(categories: next).normalized();
  }

  VolunteerFilter copyWith({
    VolunteerEligibility? eligibility,
    Set<VolunteerCategory>? categories,
    Set<WorkRegion>? regions,
    VolunteerFreeTime? freeTime,
    bool? Function()? online,
    bool? includeUpcoming,
  }) => VolunteerFilter(
    eligibility: eligibility ?? this.eligibility,
    categories: categories ?? this.categories,
    regions: regions ?? this.regions,
    freeTime: freeTime ?? this.freeTime,
    online: online == null ? this.online : online(),
    includeUpcoming: includeUpcoming ?? this.includeUpcoming,
  );

  /// The same conditions in their plainest form: picking exactly the
  /// default categories is picking none.
  VolunteerFilter normalized() => copyWith(
    categories: setEquals(categories, VolunteerCategory.defaultFeed)
        ? const {}
        : categories,
    regions: regions.where((r) => r != WorkRegion.unknown).toSet(),
  );

  Map<String, Object?> toJson() => {
    'eligibility': eligibility.serverValue,
    'categories': [for (final c in categories) c.serverValue],
    'regions': [for (final r in regions) r.name],
    'days': [
      for (final day in freeTime.days) day.toIso8601String().substring(0, 10),
    ],
    'weekdays': [for (final d in freeTime.weekdays) d.serverValue],
    'timeSlots': [for (final s in freeTime.timeSlots) s.serverValue],
    'online': online,
    'includeUpcoming': includeUpcoming,
  };

  factory VolunteerFilter.fromJson(Map<String, dynamic> json) {
    final days = parseVolunteerList(json['days'], parseVolunteerDate).toSet();
    return VolunteerFilter(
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
      freeTime: VolunteerFreeTime(
        days: days,
        weekdays: days.isEmpty
            ? parseVolunteerList(json['weekdays'], Weekday.tryParse).toSet()
            : const {},
        timeSlots: parseVolunteerList(
          json['timeSlots'],
          VolunteerTimeSlot.tryParse,
        ).toSet(),
      ),
      online: json['online'] as bool?,
      includeUpcoming: json['includeUpcoming'] as bool? ?? true,
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is VolunteerFilter &&
      other.eligibility == eligibility &&
      setEquals(other.categories, categories) &&
      setEquals(other.regions, regions) &&
      other.freeTime == freeTime &&
      other.online == online &&
      other.includeUpcoming == includeUpcoming;

  @override
  int get hashCode => Object.hash(
    eligibility,
    Object.hashAllUnordered(categories),
    Object.hashAllUnordered(regions),
    freeTime,
    online,
    includeUpcoming,
  );
}
