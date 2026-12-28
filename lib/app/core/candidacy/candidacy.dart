import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// Where the days of a step come from, which says how far they can be relied
/// on.
enum DaysSource {
  /// Read out of the posting, and changed with it.
  posting,

  /// Set by the person, and left alone.
  own,

  /// The posting has not told of any so far.
  open,

  /// The person cleared what there was.
  cleared,
}

/// A job somebody applied for, or is about to, and the days of what follows.
/// Whether it went well is never asked, nor kept: whoever is done with it takes
/// it off the list.
@immutable
class Candidacy {
  const Candidacy({
    required this.postingId,
    this.appliedOn,
    this.schedule = SelectionSchedule.none,
    this.own = const {},
    this.alarm = true,
  });

  factory Candidacy.fromValue(int postingId, Map<String, dynamic> value) =>
      Candidacy(
        postingId: postingId,
        appliedOn: switch (value[_appliedOn]) {
          final String iso => DateTime.tryParse('${iso}T00:00:00Z'),
          _ => null,
        },
        schedule: SelectionSchedule.fromJson(value),
        own: {
          for (final step in SelectionStep.values)
            if (value[_manualKeyOf(step)] == true) step,
        },
        alarm: value[_alarm] != false,
      );

  static const _appliedOn = 'appliedOn';
  static const _alarm = 'alarm';
  static String _manualKeyOf(SelectionStep step) => '${step.name}Manual';

  final int postingId;

  /// The day they applied, null while they get ready to.
  final DateTime? appliedOn;
  final SelectionSchedule schedule;

  /// The steps whose days the person set or cleared themself.
  final Set<SelectionStep> own;

  /// Whether to tell of what comes, and of days that change.
  final bool alarm;

  bool get hasApplied => appliedOn != null;

  DaysSource sourceOf(SelectionStep step) =>
      switch ((schedule[step], own.contains(step))) {
        (null, false) => DaysSource.open,
        (null, true) => DaysSource.cleared,
        (_, true) => DaysSource.own,
        (_, false) => DaysSource.posting,
      };

  Candidacy copyWith({
    DateTime? Function()? appliedOn,
    SelectionSchedule? schedule,
    Set<SelectionStep>? own,
    bool? alarm,
  }) => Candidacy(
    postingId: postingId,
    appliedOn: appliedOn == null ? this.appliedOn : appliedOn(),
    schedule: schedule ?? this.schedule,
    own: own ?? this.own,
    alarm: alarm ?? this.alarm,
  );

  /// The same with [step] on [days], or on none, by the person's own word or
  /// by the posting's.
  Candidacy on(
    SelectionStep step,
    SelectionDays? days, {
    required bool isOwn,
  }) => copyWith(
    schedule: schedule.on(step, days),
    own: isOwn ? {...own, step} : ({...own}..remove(step)),
  );

  /// The same once the posting tells of [now] where it told of [before]. Its
  /// days take the place of its earlier ones. What somebody set themself stays,
  /// and a day they cleared does not come back unless it is another one. A day
  /// gone from the posting stays: it may only not have been read.
  Candidacy following(
    SelectionSchedule now, {
    required SelectionSchedule before,
  }) {
    var next = this;
    for (final step in SelectionStep.values) {
      final posted = now[step];
      if (posted == null || posted == schedule[step]) continue;
      final isOwn = own.contains(step);
      if (isOwn && (schedule[step] != null || posted == before[step])) continue;
      next = next.on(step, posted, isOwn: false);
    }
    return next;
  }

  /// Whether [step] is behind them on [today]. One without a day is once a
  /// later one has come.
  bool isOver(SelectionStep step, DateTime today) => switch (schedule[step]) {
    final days? => days.last.isBefore(today),
    null =>
      SelectionStep.values
          .skip(step.index + 1)
          .any((later) => schedule[later]?.first.isAfter(today) == false),
  };

  Map<String, dynamic> toValue() => {
    _appliedOn: appliedOn == null ? null : AppUtils.formatIsoDate(appliedOn!),
    for (final step in SelectionStep.values) ...{
      ...schedule.fieldsOf(step),
      _manualKeyOf(step): own.contains(step),
    },
    _alarm: alarm,
  };

  @override
  bool operator ==(Object other) =>
      other is Candidacy &&
      other.postingId == postingId &&
      other.appliedOn == appliedOn &&
      other.schedule == schedule &&
      setEquals(other.own, own) &&
      other.alarm == alarm;

  @override
  int get hashCode => Object.hash(
    postingId,
    appliedOn,
    schedule,
    Object.hashAllUnordered(own),
    alarm,
  );
}

/// Interviews of several places on the same days.
@immutable
class InterviewClash {
  const InterviewClash({
    required this.days,
    required this.postings,
    this.wayOut,
  });

  /// The days on which all of [postings] hold one.
  final SelectionDays days;

  /// The places, by the ids of their postings.
  final List<int> postings;

  /// One of them that has interviews on another day too, with nothing else on
  /// it: the place to ask for that day.
  final ({int posting, DateTime day})? wayOut;

  /// Those of [candidacies] still to come on [today], from the first day on.
  static List<InterviewClash> among(
    Iterable<Candidacy> candidacies, {
    required DateTime today,
  }) {
    /// Who holds interviews on each day.
    final holders = <DateTime, List<int>>{};
    for (final candidacy in candidacies) {
      final days = candidacy.schedule[SelectionStep.interview];
      if (days == null) continue;
      for (
        var day = days.first;
        !day.isAfter(days.last);
        day = day.add(const Duration(days: 1))
      ) {
        if (day.isBefore(today)) continue;
        (holders[day] ??= []).add(candidacy.postingId);
      }
    }
    final days = holders.keys.toList()..sort();

    final runs = <(SelectionDays, List<int>)>[];
    for (final day in days) {
      final postings = holders[day]!;
      if (postings.length < 2) continue;
      if (runs.lastOrNull case (final run, final same)
          when listEquals(same, postings) &&
              day.difference(run.last).inDays == 1) {
        runs.last = (SelectionDays(run.first, day), same);
      } else {
        runs.add((SelectionDays(day), postings));
      }
    }
    return [
      for (final (run, postings) in runs)
        InterviewClash(
          days: run,
          postings: postings,
          wayOut: [
            for (final day in days)
              if (holders[day] case [final only] when postings.contains(only))
                (posting: only, day: day),
          ].firstOrNull,
        ),
    ];
  }
}
