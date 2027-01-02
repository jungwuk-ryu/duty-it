import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';

/// One stretch of work with its times, in Korea's wall-clock time kept in UTC
/// fields: hours between two of them come out right wherever the phone is.
class DutyShift {
  const DutyShift({
    required this.day,
    required this.type,
    required this.start,
    required this.end,
    this.calledOut = false,
    this.standby = false,
  });

  /// The one of [day] with the times of [type], which has to have some.
  factory DutyShift.timed(DateTime day, DutyType type, {bool standby = false}) {
    final start = day.add(Duration(minutes: type.startMinute!));
    return DutyShift(
      day: day,
      type: type,
      start: start,
      end: start.add(Duration(minutes: type.length)),
      standby: standby,
    );
  }

  /// The day of the roster it belongs to, the one it starts on.
  final DateTime day;
  final DutyType type;
  final DateTime start;
  final DateTime end;

  /// Time called in from standby.
  final bool calledOut;

  /// A whole standby, at a hospital that counts all of it as work.
  final bool standby;

  bool get isNight => type.isNight;
  int get minutes => end.difference(start).inMinutes;

  /// Of them, those between ten at night and six in the morning.
  int get nightMinutes => DutyType.nightOverlap(
    start.difference(day).inMinutes,
    end.difference(day).inMinutes,
  );

  bool isOnAt(DateTime now) => !now.isBefore(start) && now.isBefore(end);
}

/// Why a rest before a duty is worth a warning.
enum ShortRest {
  /// Under eleven hours between two duties.
  underElevenHours,

  /// Under two days after two or more nights in a row.
  afterNights,
}

/// The rest between two duties, where there is too little of it.
class RestGap {
  const RestGap({
    required this.reason,
    required this.before,
    required this.after,
    required this.nights,
  });

  final ShortRest reason;
  final DutyShift before;
  final DutyShift after;

  /// How many nights in a row ended with [before].
  final int nights;

  /// None when the two run into each other.
  Duration get rest {
    final gap = after.start.difference(before.end);
    return gap.isNegative ? Duration.zero : gap;
  }
}

/// Where a day stands in a run of days alike: [index] of [length], from 1.
typedef DutyRun = ({int index, int length});

/// A roster as it stands: the duties in use and what each day holds, with
/// everything that follows from them. An edit makes another one; this one never
/// changes.
///
/// Days are midnights in UTC, as [DateTime.utc] makes them. A day nothing was
/// entered for is unknown, never a day off.
class DutyRoster {
  DutyRoster({
    Map<String, DutyType> types = const {},
    Map<DateTime, DutyDay> days = const {},
  }) : types = Map.unmodifiable({...DutyType.builtInById, ...types}),
       days = Map.unmodifiable(days);

  /// Reads what was saved or sent: duties by their id, days by their date. A
  /// date that is none is left out.
  factory DutyRoster.fromValues({
    required Map<String, Map<String, dynamic>> types,
    required Map<String, Map<String, dynamic>> days,
  }) => DutyRoster(
    types: {
      for (final MapEntry(key: id, :value) in types.entries)
        id: DutyType.fromValue(id, value),
    },
    days: {
      for (final MapEntry(key: date, :value) in days.entries)
        if (DutyDay.fromValue(value) case final day when !day.isEmpty)
          ?AppUtils.parseIsoDate(date): day,
    },
  );

  static final empty = DutyRoster();

  /// Every duty by its id, the ones everyone starts with among them.
  final Map<String, DutyType> types;
  final Map<DateTime, DutyDay> days;

  static const minimumRest = Duration(hours: 11);
  static const restAfterNights = Duration(hours: 48);

  static DateTime dayAfter(DateTime day, [int days = 1]) =>
      DateTime.utc(day.year, day.month, day.day + days);

  static int daysIn(DateTime month) =>
      DateTime.utc(month.year, month.month + 1, 0).day;

  /// Every day of [month], first to last.
  static Iterable<DateTime> daysOf(DateTime month) => Iterable.generate(
    daysIn(month),
    (index) => DateTime.utc(month.year, month.month, index + 1),
  );

  /// Whether there are duties in [year] that are still to come [after] a day.
  bool hasPlans(int year, {required DateTime after}) => days.entries.any(
    (entry) =>
        entry.key.year == year &&
        entry.key.isAfter(after) &&
        entry.value.typeId != null,
  );

  DutyDay dayOf(DateTime day) => days[day] ?? DutyDay.empty;

  /// The duty on [day], null when none was entered. One whose type this phone
  /// has not been told of yet is a letter nobody knows.
  DutyType? typeOn(DateTime day) {
    final id = days[day]?.typeId;
    return id == null ? null : types[id] ?? DutyType.unknown(id);
  }

  bool isNight(DateTime day) => typeOn(day)?.isNight ?? false;
  bool isOff(DateTime day) => typeOn(day)?.isOff ?? false;

  /// The day off right after a night: its morning goes to sleep.
  bool isRecovery(DateTime day) => isOff(day) && isNight(dayAfter(day, -1));

  /// Whether anything was entered for [month].
  bool hasMonth(DateTime month) => daysOf(month).any((d) => typeOn(d) != null);

  /// The first and last days a duty was entered for.
  late final DateTime? firstDay = _dutyDays.firstOrNull;
  late final DateTime? lastDay = _dutyDays.lastOrNull;

  late final List<DateTime> _dutyDays = [
    for (final entry in days.entries)
      if (entry.value.typeId != null) entry.key,
  ]..sort();

  /// Days somebody asked to have off.
  late final Set<DateTime> wishes = {
    for (final entry in days.entries)
      if (entry.value.wishedOff) entry.key,
  };

  /// Types in the order lists show them, without the archived ones and the
  /// letters nobody explained.
  late final List<DutyType> usable = [
    for (final type in types.values)
      if (!type.archived && type.kind != DutyKind.unknown) type,
  ]..sort(DutyType.compare);

  /// How many days have the type [id].
  int countOf(String id) => days.values.where((day) => day.typeId == id).length;

  /// The shift on [day], null on a day off or for a duty without set times.
  DutyShift? shiftOn(DateTime day) {
    final type = typeOn(day);
    if (type == null || !type.isShift || !type.hasTimes) return null;
    return DutyShift.timed(day, type);
  }

  /// The times called in from the standby on [day].
  List<DutyShift> callOutsOn(DateTime day) {
    final type = typeOn(day);
    if (type == null || type.kind != DutyKind.call) return const [];
    return [
      for (final span in dayOf(day).callOuts)
        DutyShift(
          day: day,
          type: type,
          start: day.add(Duration(minutes: span.start)),
          end: day.add(Duration(minutes: span.end)),
          calledOut: true,
        ),
    ]..sort(_byStart);
  }

  /// What counts as work of the standby on [day], as the hospital counts it:
  /// all of it, or the times called in.
  List<DutyShift> standbyWorkOn(DateTime day) => switch (typeOn(day)) {
    final type?
        when type.kind == DutyKind.call &&
            type.countsWholeStandby &&
            type.hasTimes =>
      [DutyShift.timed(day, type, standby: true)],
    _ => callOutsOn(day),
  };

  static int _byStart(DutyShift a, DutyShift b) => a.start.compareTo(b.start);

  /// Every shift, the first to start first.
  late final List<DutyShift> shifts = [
    for (final day in _dutyDays) ?shiftOn(day),
  ]..sort(_byStart);

  /// The duties of [kind] that have been worked or are ahead, the most usual
  /// one of late first. Where there is none, the one everyone starts with.
  List<DutyType> usualOf(DutyKind kind) {
    final counts = <String, int>{};
    final lately = shifts.reversed.map((shift) => shift.type);
    for (final type in lately.where((type) => type.kind == kind).take(60)) {
      counts[type.id] = (counts[type.id] ?? 0) + 1;
    }
    if (counts.isEmpty) {
      final first = DutyType.builtIn.firstWhere((type) => type.kind == kind);
      final own = types[first.id];
      return [own != null && own.kind == kind && own.hasTimes ? own : first];
    }
    final ids = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final id in ids) types[id]!];
  }

  /// Everything that counts as work: the shifts, and standby as the hospital
  /// counts it.
  late final List<DutyShift> work = [
    ...shifts,
    for (final day in _dutyDays) ...standbyWorkOn(day),
  ]..sort(_byStart);

  /// The rests that are too short, by the day of the duty after them.
  late final Map<DateTime, RestGap> shortRests = _findShortRests();

  Map<DateTime, RestGap> _findShortRests() {
    final found = <DateTime, RestGap>{};
    for (var i = 1; i < work.length; i++) {
      final before = work[i - 1];
      final after = work[i];
      // Being called in is not something to rest up for beforehand.
      if (after.calledOut) continue;
      final nights = before.isNight ? nightRun(before.day).index : 0;
      final rest = after.start.difference(before.end);
      final reason = nights >= 2 && !after.isNight && rest < restAfterNights
          ? ShortRest.afterNights
          : rest < minimumRest
          ? ShortRest.underElevenHours
          : null;
      if (reason == null) continue;
      found[after.day] = RestGap(
        reason: reason,
        before: before,
        after: after,
        nights: nights,
      );
    }
    return found;
  }

  /// What was worked before the shift on [day], null for the first.
  DutyShift? workBefore(DateTime day) {
    final index = work.indexWhere(
      (item) => !item.calledOut && !item.standby && item.day == day,
    );
    return index > 0 ? work[index - 1] : null;
  }

  /// Where [day] stands among nights, or days off, that follow each other.
  /// [index] and [length] are 0 when it is not one itself.
  DutyRun nightRun(DateTime day) => _run(day, isNight);
  DutyRun offRun(DateTime day) => _run(day, isOff);

  DutyRun _run(DateTime day, bool Function(DateTime) matches) {
    var before = 0;
    for (var d = day; matches(d); d = dayAfter(d, -1)) {
      before++;
    }
    if (before == 0) return (index: 0, length: 0);
    var after = 0;
    for (var d = dayAfter(day); matches(d); d = dayAfter(d)) {
      after++;
    }
    return (index: before, length: before + after);
  }

  /// The shift going on at [now].
  DutyShift? shiftAt(DateTime now) =>
      shifts.where((shift) => shift.isOnAt(now)).lastOrNull;

  /// The last shift that had ended by [now].
  DutyShift? shiftBefore(DateTime now) =>
      shifts.where((shift) => !shift.end.isAfter(now)).lastOrNull;

  /// The first shift to start after [now].
  DutyShift? shiftAfter(DateTime now) =>
      shifts.where((shift) => shift.start.isAfter(now)).firstOrNull;
}
