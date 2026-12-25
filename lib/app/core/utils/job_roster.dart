import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';

/// A job's working hours as nurses read a duty roster: which of the day,
/// evening and night shifts it has, or its hours when it keeps to the
/// daytime. What a posting leaves out or tells in two ways gets [words]
/// instead of a guess.
class JobRoster {
  const JobRoster({
    this.choices = const [],
    this.hours,
    this.caption,
    this.words,
    this.spoken = '',
  });

  /// The shifts each of its jobs has: one set for a ward that rotates, more
  /// for a posting that hires for "3교대 또는 상근". Empty when nobody can tell.
  final List<Set<ShiftTime>> choices;

  /// What stands in for the shifts of a daytime job: `9:00–18:00`, `상근`.
  final String? hours;

  /// A few words under the shifts: `3교대`, `나이트 전담`, `주 5일`.
  final String? caption;

  /// Said in place of the shifts when they cannot be drawn.
  final String? words;

  /// All of it, for a screen reader.
  final String spoken;

  /// Every shift that one of its jobs has.
  Set<ShiftTime> get times => {for (final choice in choices) ...choice};

  /// Whether one of its jobs keeps to the [chosen] shifts. One that does not
  /// tell its shifts cannot be known to.
  bool keepsTo(Set<ShiftTime> chosen) => choices.any(chosen.containsAll);

  static final _cache = Expando<JobRoster>();

  static JobRoster of(JobPosting job) =>
      _cache[job] ??= JobRoster.read(JobBrief.hoursOf(job));

  factory JobRoster.read(JobWorkHours? hours) {
    if (hours == null) {
      return const JobRoster(words: '근무 미등록', spoken: '근무 시간 미등록');
    }
    if (hours.isInDoubt) {
      return const JobRoster(words: '확인 필요', spoken: '근무 시간은 확인이 필요해요');
    }
    final drawn = {for (final shift in hours.shifts) ...shift.times};
    final told = [
      if (hours.patterns.isEmpty && drawn.isNotEmpty) drawn,
      for (final pattern in hours.patterns) _timesOf(pattern, drawn),
    ];
    final choices = [for (final times in told) ?times];
    if (choices.length < told.length || choices.isEmpty) {
      // The shifts of one of its jobs would pass for those of all.
      final words = hours.isOnlyWeek
          ? hours.week.first
          : hours.patterns.map((pattern) => pattern.label).join('·');
      return JobRoster(
        choices: choices,
        words: words.isEmpty ? '공고 참고' : words,
        spoken: words.isEmpty ? '근무 시간은 공고 참고' : hours.headline,
      );
    }

    final weekday = hours.weekdayShift;
    final isVaried = hours.patterns.isEmpty && weekday == null;
    final isDaytime =
        choices.every((times) => times.every((it) => it == ShiftTime.day)) &&
        !hours.patterns.contains(JobShiftPattern.day);
    // An hour at a care centre in the afternoon is no evening shift.
    final isVisit =
        hours.patterns.isEmpty && weekday != null && weekday.minutes < 6 * 60;
    if (isDaytime || isVisit) {
      return JobRoster(
        choices: choices,
        hours: weekday != null
            ? _range(weekday)
            : hours.patterns.contains(JobShiftPattern.regular)
            ? '상근'
            : '주간',
        caption: hours.worksSaturdays
            ? '토요일도 근무'
            : weekday == null && hours.shifts.isNotEmpty
            ? _variety(hours)
            : hours.week.firstOrNull,
        spoken: [
          if (isVaried) '주간 근무',
          if (isVaried && hours.worksSaturdays) '토요일도 근무',
          hours.headline,
        ].join(', '),
      );
    }
    // The sentence on several hours or on many jobs does not name the shifts.
    final names = [
      if (isVaried || hours.patterns.length > 2)
        for (final time in ShiftTime.values)
          if (choices.any((times) => times.contains(time))) time.label,
    ];
    return JobRoster(
      choices: choices,
      caption: _captionOf(hours),
      spoken: [
        if (names.isNotEmpty) '${names.join('·')} 근무',
        hours.headline,
      ].join(', '),
    );
  }

  static Set<ShiftTime>? _timesOf(
    JobShiftPattern pattern,
    Set<ShiftTime> drawn,
  ) => switch (pattern) {
    JobShiftPattern.three || JobShiftPattern.allShifts => const {
      ShiftTime.day,
      ShiftTime.evening,
      ShiftTime.night,
    },
    JobShiftPattern.two ||
    JobShiftPattern.dayNight => const {ShiftTime.day, ShiftTime.night},
    JobShiftPattern.dayEvening => const {ShiftTime.day, ShiftTime.evening},
    JobShiftPattern.eveningNight => const {ShiftTime.evening, ShiftTime.night},
    JobShiftPattern.day ||
    JobShiftPattern.daytime ||
    JobShiftPattern.regular => const {ShiftTime.day},
    JobShiftPattern.evening => const {ShiftTime.evening},
    JobShiftPattern.night => const {ShiftTime.night},
    // "교대" does not say through which shifts.
    JobShiftPattern.rotating => drawn.length > 1 ? drawn : null,
  };

  static String? _captionOf(JobWorkHours hours) {
    final patterns = hours.patterns;
    switch (patterns) {
      case []:
        final shift = hours.weekdayShift;
        return shift == null ? _variety(hours) : _range(shift);
      // The shifts say it themselves, and it would not fit.
      case [JobShiftPattern.allShifts]:
        return null;
      case [final only]:
        return hours.isDedicated ? '${only.label} 전담' : only.label;
      default:
        final both = patterns.map((pattern) => pattern.label).join('·');
        return both.length <= 7 ? both : '${patterns.length}가지 근무';
    }
  }

  static String _variety(JobWorkHours hours) =>
      hours.shifts.every((shift) => shift.isWeekdays)
      ? '요일별 다름'
      : '시간대 ${hours.shifts.length}가지';

  static String _range(JobShift shift) =>
      '${_short(shift.start)}–${_short(shift.end)}';

  /// `9:00`, without the zero that a narrow cell has no room for.
  static String _short(int minutes) =>
      JobShift.clock(minutes).replaceFirst(RegExp('^0(?=\\d:)'), '');
}
