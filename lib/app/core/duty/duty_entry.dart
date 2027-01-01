import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:flutter/foundation.dart';

/// What a duty is called in the phone's calendar.
enum DutyEntryName {
  name('NAME'),
  letter('LETTER'),
  hours('HOURS');

  const DutyEntryName(this.code);

  /// How it is saved, and how the server writes it for a calendar address.
  final String code;

  static DutyEntryName fromCode(Object? code) =>
      values.firstWhere((style) => style.code == code, orElse: () => name);

  /// Such as `나이트`, `N` or `23–07`. A letter nobody explained has only
  /// itself, and a day off no hours.
  String of(DutyType type) => switch (this) {
    _ when type.kind == DutyKind.unknown => type.letter,
    letter => type.letter,
    hours => DutyWords.shortHours(type) ?? type.name,
    name => type.name,
  };
}

/// How the roster goes into the phone's calendar.
@immutable
class DutyEntryStyle {
  const DutyEntryStyle({
    this.naming = DutyEntryName.name,
    this.includesDaysOff = true,
    this.isTimed = false,
  });

  factory DutyEntryStyle.fromValue(Map<String, dynamic> value) {
    const usual = DutyEntryStyle();
    bool field(String name, {required bool orElse}) =>
        value[name] is bool ? value[name] as bool : orElse;
    return DutyEntryStyle(
      naming: DutyEntryName.fromCode(value['nameStyle']),
      includesDaysOff: field('includesDaysOff', orElse: usual.includesDaysOff),
      isTimed: field('timed', orElse: usual.isTimed),
    );
  }

  final DutyEntryName naming;
  final bool includesDaysOff;

  /// Whether duties run from their start to their end, instead of all day. A
  /// night is one piece either way.
  final bool isTimed;

  DutyEntryStyle copyWith({
    DutyEntryName? naming,
    bool? includesDaysOff,
    bool? isTimed,
  }) => DutyEntryStyle(
    naming: naming ?? this.naming,
    includesDaysOff: includesDaysOff ?? this.includesDaysOff,
    isTimed: isTimed ?? this.isTimed,
  );

  Map<String, dynamic> toValue() => {
    'nameStyle': naming.code,
    'includesDaysOff': includesDaysOff,
    'timed': isTimed,
  };

  @override
  bool operator ==(Object other) =>
      other is DutyEntryStyle &&
      other.naming == naming &&
      other.includesDaysOff == includesDaysOff &&
      other.isTimed == isTimed;

  @override
  int get hashCode => Object.hash(naming, includesDaysOff, isTimed);
}

/// One duty the way it is written in the phone's calendar.
@immutable
class DutyEntry {
  const DutyEntry({
    required this.title,
    required this.start,
    required this.end,
    required this.isAllDay,
  });

  /// What [day] of [roster] comes to, null for nothing to write.
  static DutyEntry? of(DutyRoster roster, DateTime day, DutyEntryStyle style) {
    final type = roster.typeOn(day);
    if (type == null || type.isOff && !style.includesDaysOff) return null;
    final title = style.naming.of(type).trim();
    final isTimed = style.isTimed && type.hasTimes && !type.isOff;
    final start = day.add(Duration(minutes: isTimed ? type.startMinute! : 0));
    return DutyEntry(
      title: title.isEmpty ? '근무' : title,
      start: start,
      end: isTimed
          ? start.add(Duration(minutes: type.length))
          : DutyRoster.dayAfter(day),
      isAllDay: !isTimed,
    );
  }

  /// The calendar of their own that duties go into.
  static const calendarName = '듀잇 근무';

  /// Written into each of them, for those who find it in their calendar.
  static const note = '$_mark 듀잇에서 바꾸면 여기도 바뀌어요.';
  static const _mark = '듀잇에서 넣은 근무예요.';

  /// Whether an event with this [description] is a duty the app wrote, and not
  /// something somebody added to that calendar by hand.
  static bool wrote(String? description) =>
      description?.startsWith(_mark) ?? false;

  final String title;

  /// Korea's wall clock. One that lasts all day ends with the next midnight.
  final DateTime start;
  final DateTime end;
  final bool isAllDay;

  @override
  bool operator ==(Object other) =>
      other is DutyEntry &&
      other.title == title &&
      other.start == start &&
      other.end == end &&
      other.isAllDay == isAllDay;

  @override
  int get hashCode => Object.hash(title, start, end, isAllDay);

  @override
  String toString() => 'DutyEntry($title $start–$end)';
}
