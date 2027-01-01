import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:flutter/foundation.dart';

/// What somebody wants under the duties of the widgets that show weeks.
@immutable
sealed class UnderDuties {
  const UnderDuties();

  /// Reads what [toValue] wrote. Anything else shows nothing: what a home
  /// screen says is not to be guessed.
  factory UnderDuties.fromValue(Object? value) => switch (value) {
    null => const UnderEntries(),
    {'friend': final int id} => UnderFriend(id),
    _ => const UnderNothing(),
  };

  /// Null for what everybody begins with.
  Object? toValue();
}

/// Appointments, applications and bookmarks.
class UnderEntries extends UnderDuties {
  const UnderEntries();

  @override
  Object? toValue() => null;
}

/// The duties alone.
class UnderNothing extends UnderDuties {
  const UnderNothing();

  @override
  Object? toValue() => 'nothing';
}

/// The duties of a friend.
class UnderFriend extends UnderDuties {
  const UnderFriend(this.id);

  final int id;

  @override
  Object? toValue() => {'friend': id};

  @override
  bool operator ==(Object other) => other is UnderFriend && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// What stands under the duties of the widgets, as far as they can be turned.
///
/// A widget lays it out itself: how much fits is known only there, and what is
/// over by then as well.
@immutable
sealed class WidgetUnderDuties {
  const WidgetUnderDuties();

  static const version = 1;

  Map<String, Object?> toJson();
}

class NothingUnderDuties extends WidgetUnderDuties {
  const NothingUnderDuties();

  @override
  Map<String, Object?> toJson() => {'version': WidgetUnderDuties.version};
}

class EntriesUnderDuties extends WidgetUnderDuties {
  const EntriesUnderDuties._(this.chips);

  /// Keeps those of [chips] from [from] to [to].
  factory EntriesUnderDuties.of(
    Iterable<CalendarChip> chips, {
    required DateTime from,
    required DateTime to,
  }) {
    final shown = [
      for (final chip in chips)
        if (!chip.lastDay.isBefore(from) && !chip.firstDay.isAfter(to)) chip,
    ]..sort((a, b) => a.firstDay.compareTo(b.firstDay));
    // Too many are left out where nobody looks for a while.
    return EntriesUnderDuties._(
      [...shown.take(_most)]..sort(DutyWeekMarks.byWeight),
    );
  }

  /// A launcher reads the file each time it draws.
  static const _most = 500;

  /// Longer than a week of the widest widget has room for.
  static const _longest = 40;

  /// In the order in which they get their room.
  final List<CalendarChip> chips;

  @override
  Map<String, Object?> toJson() => {
    'version': WidgetUnderDuties.version,
    'entries': [
      for (final chip in chips)
        {
          'from': AppUtils.formatIsoDate(chip.firstDay),
          'to': AppUtils.formatIsoDate(chip.lastDay),
          'tone': chip.type.tone.name,
          'names': namesOf(chip.label),
          'spoken': ?_spokenOf(chip),
          if (chip.count > 1) 'count': chip.count,
        },
    ],
  };

  /// What a screen reader says where the name is not enough: the calendar
  /// tells by a color what it is.
  static String? _spokenOf(CalendarChip chip) {
    final kind = chip.type.label;
    if (chip.type == .device || chip.label == kind) return null;
    return '$kind ${chip.count > 1 ? '${chip.count}개' : chip.label}';
  }

  /// What stands for [label] by the room there is, the best first. Where not
  /// even the last fits, letters leave its end.
  @visibleForTesting
  static List<String> namesOf(String label) {
    final all = shorterNames(label).toList();
    final names = {
      for (final name in all)
        if (name.runes.length <= _longest) name,
    }.toList();
    final last = String.fromCharCodes(all.last.runes.take(_longest));
    return [...names, if (names.lastOrNull != last) last];
  }
}

class FriendUnderDuties extends WidgetUnderDuties {
  const FriendUnderDuties({
    required this.name,
    required this.types,
    required this.sharedOff,
  });

  final String name;

  /// Their duties, as far as they show them.
  final Map<DateTime, DutyType> types;

  /// The days we both have off.
  final Set<DateTime> sharedOff;

  static String titleOf(String name, {bool hidesNames = false}) =>
      '아래는 ${hidesNames ? '친구' : '$name님'} 근무';

  @override
  Map<String, Object?> toJson() {
    final (light, dark) = FriendFace.toneOf(name);
    return {
      'version': WidgetUnderDuties.version,
      'friend': {
        'title': titleOf(name),
        'hiddenTitle': titleOf(name, hidesNames: true),
        'name': '$name님',
        'hiddenName': '친구',
        'colors': [
          for (final color in [light, dark]) color.toARGB32() & 0xFFFFFF,
        ],
        'days': [
          for (final MapEntry(key: day, value: type) in types.entries)
            {
              'day': AppUtils.formatIsoDate(day),
              'letter': type.letter,
              'name': type.name,
              if (type.isOff) 'isOff': true,
              if (sharedOff.contains(day)) 'isShared': true,
            },
        ],
      },
    };
  }
}
