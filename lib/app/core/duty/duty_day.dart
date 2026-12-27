import 'package:flutter/foundation.dart';

/// Time called in from standby, in minutes from midnight of the duty's day. It
/// passes 24:00 when it runs into the next one.
typedef CallOut = ({int start, int end});

/// What one day of the roster holds: the duty, and what was written down about
/// it. A night duty is on the day it starts.
@immutable
class DutyDay {
  const DutyDay({
    this.typeId,
    this.overtimeMinutes,
    this.mealSkipped = false,
    this.wishedOff = false,
    this.callOuts = const [],
  });

  /// Reads what was saved or sent. A field it cannot make sense of is taken as
  /// not set.
  factory DutyDay.fromValue(Map<String, dynamic> value) {
    T? field<T>(String name) => value[name] is T ? value[name] as T : null;
    return DutyDay(
      typeId: field<String>('typeId'),
      overtimeMinutes: field<int>('overtimeMinutes'),
      mealSkipped: field<bool>('mealSkipped') ?? false,
      wishedOff: field<bool>('wishedOff') ?? false,
      callOuts: [
        for (final span in field<List>('callOuts') ?? const [])
          if (span
              case {'startMinute': final int start, 'endMinute': final int end}
              when start < end)
            (start: start, end: end),
      ],
    );
  }

  /// The duty type, null while only a wish for the day off is in.
  final String? typeId;

  /// Null until it is written down; 0 for having left on time.
  final int? overtimeMinutes;
  final bool mealSkipped;

  /// The person asked for this day off.
  final bool wishedOff;
  final List<CallOut> callOuts;

  static const empty = DutyDay();
  static const maxCallOuts = 10;

  /// Nothing is written down for the day.
  bool get isEmpty => this == empty;

  Map<String, dynamic> toValue() => {
    'typeId': typeId,
    'overtimeMinutes': overtimeMinutes,
    'mealSkipped': mealSkipped,
    'wishedOff': wishedOff,
    'callOuts': callOutsValue(callOuts),
  };

  static List<Map<String, int>> callOutsValue(List<CallOut> callOuts) => [
    for (final span in callOuts)
      {'startMinute': span.start, 'endMinute': span.end},
  ];

  @override
  bool operator ==(Object other) =>
      other is DutyDay &&
      other.typeId == typeId &&
      other.overtimeMinutes == overtimeMinutes &&
      other.mealSkipped == mealSkipped &&
      other.wishedOff == wishedOff &&
      listEquals(other.callOuts, callOuts);

  @override
  int get hashCode => Object.hash(
    typeId,
    overtimeMinutes,
    mealSkipped,
    wishedOff,
    Object.hashAll(callOuts),
  );

  @override
  String toString() => 'DutyDay(${toValue()})';
}
