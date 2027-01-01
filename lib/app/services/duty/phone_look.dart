import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/services/duty/phone_notes.dart';
import 'package:flutter/foundation.dart';

/// What the events of a phone's calendars are to somebody, by the IDs of their
/// instances.
@immutable
class PhoneLook {
  const PhoneLook({
    this.duties = const {},
    this.repeated = const {},
    this.foreign = const {},
  });

  /// Looks at [events] for whoever has [roster], with what titles are [known]
  /// to stand for. Nothing in the calendars that are [readOnly] is their own,
  /// while they did put the [outings] there themselves.
  factory PhoneLook.at(
    List<Event> events, {
    required DutyRoster roster,
    KnownSigns known = const KnownSigns(),
    Set<String> readOnly = const {},
    Set<String> outings = const {},
  }) {
    if (events.isEmpty) return const PhoneLook();
    final (:all, :own) = DutyNotes.dutiesAmong(
      events.map(PhoneNotes.noteOf),
      roster: roster,
      known: known,
    );
    final duties = {for (final note in all) note.id};
    bool isOwn(Event event) =>
        !duties.contains(event.instanceId) &&
        !readOnly.contains(event.calendarId) &&
        event.status != EventStatus.canceled &&
        (event.isAllDay
            ? outings.contains(event.eventId) || _outing.hasMatch(event.title)
            : event.availability != EventAvailability.free);
    return PhoneLook(
      duties: duties,
      repeated: {for (final note in own) note.id},
      foreign: {
        for (final event in events)
          if (!isOwn(event)) event.instanceId,
      },
    );
  }

  /// Duties somebody keeps there, whoever it is.
  final Set<String> duties;

  /// Those of them that are in the roster as well, and would show twice.
  final Set<String> repeated;

  /// All that a duty cannot be in the way of: the duties themselves, what was
  /// called off or takes none of their time, and what is somebody else's.
  /// Whole days are among it, unless one is away then: as often they only mark
  /// what goes on.
  final Set<String> foreign;

  static final _outing = RegExp(
    r'여행|캠핑|글램핑|펜션|호텔|리조트|투어|워크[숍샵]|학회|연수|엠티|\d\s?박'
    r'|\bMT\b|\btrip\b|\btour\b',
    caseSensitive: false,
  );

  @override
  bool operator ==(Object other) =>
      other is PhoneLook &&
      setEquals(other.duties, duties) &&
      setEquals(other.repeated, repeated) &&
      setEquals(other.foreign, foreign);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(duties),
    Object.hashAllUnordered(repeated),
    Object.hashAllUnordered(foreign),
  );
}
