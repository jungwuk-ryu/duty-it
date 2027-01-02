import 'package:flutter/foundation.dart';

/// What a duty stands for, whatever letter the ward writes it with. Its color,
/// the rest it needs, its pay and the time it leaves free all follow from this,
/// never from the letter.
enum DutyKind {
  day('DAY', '낮 근무'),
  evening('EVENING', '저녁 근무'),
  night('NIGHT', '밤 근무'),
  education('EDUCATION', '교육'),
  off('OFF', '쉬는 날'),
  leave('LEAVE', '휴가'),
  call('CALL', '대기'),

  /// A letter brought in from elsewhere that nobody has explained yet.
  unknown('UNKNOWN', '모르는 글자');

  const DutyKind(this.code, this.label);

  /// How the server writes it.
  final String code;
  final String label;

  static DutyKind fromCode(Object? code) => values.firstWhere(
    (kind) => kind.code == code,
    orElse: () => DutyKind.unknown,
  );

  /// Work done at the hospital.
  bool get isShift =>
      this == day || this == evening || this == night || this == education;

  /// A day off, a leave that takes only part of the day included.
  bool get isOff => this == off || this == leave;

  /// Whether it runs from one time to another.
  bool get hasHours => isShift || this == call;
}

const _minutesPerDay = 24 * 60;

/// One of the duties a ward uses. Days point to its [id], so a changed letter
/// or time carries over to every month already filled in.
@immutable
class DutyType {
  const DutyType({
    required this.id,
    required this.letter,
    required this.name,
    required this.kind,
    this.startMinute,
    this.endMinute,
    this.leaveQuarters = 0,
    this.sleepLeaveNights,
    this.emergencyOff = false,
    this.countsWholeStandby = false,
    this.archived = false,
    this.sortOrder = 0,
    this.color,
  });

  /// Reads what was saved or sent. A field it cannot make sense of is taken as
  /// not set, so that one odd value never hides a whole roster.
  factory DutyType.fromValue(String id, Map<String, dynamic> value) {
    T? field<T>(String name) => value[name] is T ? value[name] as T : null;
    return DutyType(
      id: id,
      letter: field<String>('letter') ?? '',
      name: field<String>('name') ?? '',
      kind: DutyKind.fromCode(value['kind']),
      startMinute: field<int>('startMinute'),
      endMinute: field<int>('endMinute'),
      leaveQuarters: field<int>('leaveQuarters') ?? 0,
      sleepLeaveNights: field<int>('sleepLeaveNights'),
      emergencyOff: field<bool>('emergencyOff') ?? false,
      countsWholeStandby: field<bool>('countsWholeStandby') ?? false,
      archived: field<bool>('archived') ?? false,
      sortOrder: field<int>('sortOrder') ?? 0,
      color: field<String>('color'),
    );
  }

  /// A letter in the roster that this phone knows nothing about.
  const DutyType.unknown(this.id, {String? letter})
    : letter = letter ?? '?',
      name = '아직 모르는 근무',
      kind = DutyKind.unknown,
      startMinute = null,
      endMinute = null,
      leaveQuarters = 0,
      sleepLeaveNights = null,
      emergencyOff = false,
      countsWholeStandby = false,
      archived = false,
      sortOrder = 0,
      color = null;

  final String id;

  /// What the ward writes in the roster, up to [maxLetterLength] characters.
  final String letter;
  final String name;
  final DutyKind kind;

  /// Minutes from midnight, both or neither. An end before the start is on the
  /// next day.
  final int? startMinute;
  final int? endMinute;

  /// How much of the yearly leave it takes, in quarters of a day.
  final int leaveQuarters;

  /// The leave earned by more nights than this in one month.
  final int? sleepLeaveNights;

  /// A day off given on the day itself, counted apart from planned ones.
  final bool emergencyOff;

  /// The hospital counts all of a standby as work, not just the time called in.
  final bool countsWholeStandby;

  /// No longer used, and so left out of lists. Past days keep showing it.
  final bool archived;
  final int sortOrder;

  /// The name of the color somebody gave it. Null for the one of its [kind].
  final String? color;

  static const maxLetterLength = 3;
  static const maxNameLength = 12;

  /// The duties everyone starts with. A server that is told only of changed
  /// ones fills in the rest with the same values, so these never change.
  static const builtIn = <DutyType>[
    DutyType(
      id: 'D',
      letter: 'D',
      name: '데이',
      kind: DutyKind.day,
      startMinute: 7 * 60,
      endMinute: 15 * 60,
    ),
    DutyType(
      id: 'E',
      letter: 'E',
      name: '이브닝',
      kind: DutyKind.evening,
      startMinute: 15 * 60,
      endMinute: 23 * 60,
    ),
    DutyType(
      id: 'N',
      letter: 'N',
      name: '나이트',
      kind: DutyKind.night,
      startMinute: 23 * 60,
      endMinute: 7 * 60,
    ),
    DutyType(
      id: 'T',
      letter: '교',
      name: '교육',
      kind: DutyKind.education,
      startMinute: 9 * 60,
      endMinute: 17 * 60,
    ),
    DutyType(id: 'O', letter: 'O', name: '오프', kind: DutyKind.off),
    DutyType(
      id: 'em',
      letter: '응',
      name: '응급 오프',
      kind: DutyKind.off,
      emergencyOff: true,
    ),
    DutyType(
      id: 'V',
      letter: '연',
      name: '연차',
      kind: DutyKind.leave,
      leaveQuarters: 4,
    ),
    DutyType(
      id: 'hf',
      letter: '반',
      name: '반차',
      kind: DutyKind.leave,
      leaveQuarters: 2,
    ),
    DutyType(id: 'sl', letter: '수', name: '수면휴가', kind: DutyKind.leave),
    DutyType(id: 'sk', letter: '병', name: '병가', kind: DutyKind.leave),
  ];

  static final builtInById = {for (final type in builtIn) type.id: type};

  bool get isBuiltIn => builtInById.containsKey(id);

  /// One of the six everybody's roster has. What these stand for stays fixed.
  bool get isBasic => const {'D', 'E', 'N', 'T', 'O', 'V'}.contains(id);

  bool get isShift => kind.isShift;
  bool get isOff => kind.isOff;
  bool get isNight => kind == DutyKind.night;

  bool get hasTimes => startMinute != null && endMinute != null;
  bool get endsNextDay => hasTimes && endMinute! <= startMinute!;

  /// How long it lasts in minutes, 0 without set times.
  int get length => hasTimes ? spanLength(startMinute!, endMinute!) : 0;

  /// How much of it falls between ten at night and six in the morning, the
  /// hours the law pays extra for.
  int get nightMinutes =>
      hasTimes ? nightOverlap(startMinute!, startMinute! + length) : 0;

  /// How long from [start] to [end], minutes from midnight. An end that is not
  /// after the start is on the next day.
  static int spanLength(int start, int end) =>
      end > start ? end - start : end - start + _minutesPerDay;

  /// How many minutes of [start] to [end] lie between 22:00 and 06:00. Both
  /// count from midnight and may run into the following days.
  static int nightOverlap(int start, int end) {
    var minutes = 0;
    for (var from = -120; from < end; from += _minutesPerDay) {
      final overlapStart = start > from ? start : from;
      final overlapEnd = end < from + 480 ? end : from + 480;
      if (overlapEnd > overlapStart) minutes += overlapEnd - overlapStart;
    }
    return minutes;
  }

  /// The same duty in the lists again, or out of them.
  DutyType archive({required bool archived}) =>
      DutyType.fromValue(id, {...toValue(), 'archived': archived});

  /// The same duty in another [color], or in the one of its kind.
  DutyType wearing(String? color) =>
      DutyType.fromValue(id, {...toValue(), 'color': color});

  Map<String, dynamic> toValue() => {
    'letter': letter,
    'name': name,
    'kind': kind.code,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'leaveQuarters': leaveQuarters,
    'sleepLeaveNights': sleepLeaveNights,
    'emergencyOff': emergencyOff,
    'countsWholeStandby': countsWholeStandby,
    'archived': archived,
    'sortOrder': sortOrder,
    'color': color,
  };

  /// Those that belong together next to each other: work by the time of day,
  /// training, days off, leaves and standbys; within one kind, the ones that
  /// were there first.
  static int compare(DutyType a, DutyType b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    if (byOrder != 0) return byOrder;
    int place(DutyType type) {
      final index = builtIn.indexWhere((other) => other.id == type.id);
      return index < 0 ? builtIn.length : index;
    }

    final byPlace = place(a).compareTo(place(b));
    return byPlace != 0 ? byPlace : a.id.compareTo(b.id);
  }

  @override
  bool operator ==(Object other) =>
      other is DutyType &&
      other.id == id &&
      mapEquals(other.toValue(), toValue());

  @override
  int get hashCode => Object.hash(id, letter, name, kind, startMinute);

  @override
  String toString() => 'DutyType($id $letter $name)';
}
