import 'package:flutter/foundation.dart';

/// What a tape across some days of a week looks like, named as the account
/// knows it.
enum TapePattern {
  stripe('줄무늬'),
  dot('물방울'),
  check('체크'),
  snowy('눈송이'),
  starry('별밤'),
  ribbon('리본'),

  /// Only what is written, over a thin line: a memo.
  ink('글씨만');

  const TapePattern(this.label);

  final String label;

  static TapePattern? fromCode(Object? code) =>
      values.where((pattern) => pattern.name == code).firstOrNull;
}

/// A tape under a week, from the day it is written down with.
@immutable
class DecorTape {
  const DecorTape({
    required this.patternCode,
    required this.days,
    this.text = '',
  });

  /// How much of a text there is room for on a tape.
  static const maxText = 10;

  /// As the account has it, which may be of a later version of the app.
  final String patternCode;

  /// How many days it runs, never past the end of its week.
  final int days;
  final String text;

  TapePattern? get pattern => TapePattern.fromCode(patternCode);

  bool get isMemo => pattern == TapePattern.ink;

  DecorTape copyWith({TapePattern? pattern, int? days, String? text}) =>
      DecorTape(
        patternCode: pattern?.name ?? patternCode,
        days: days ?? this.days,
        text: text ?? this.text,
      );

  @override
  bool operator ==(Object other) =>
      other is DecorTape &&
      other.patternCode == patternCode &&
      other.days == days &&
      other.text == text;

  @override
  int get hashCode => Object.hash(patternCode, days, text);
}
