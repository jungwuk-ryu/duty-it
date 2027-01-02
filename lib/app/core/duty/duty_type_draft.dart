import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// A duty many wards have, to fill a [DutyTypeDraft] with.
typedef DutyTypeIdea = ({
  String letter,
  String name,
  DutyKind kind,
  int? start,
  int? end,
  int leaveQuarters,
});

/// The part of a [DutyTypeDraft] that has to be looked at again.
enum DutyTypeField { letter, name, kind, times }

/// A duty while it is being written down: anything may still be missing.
class DutyTypeDraft {
  DutyTypeDraft();

  /// Starts from how somebody writes it elsewhere, a letter or a whole word.
  DutyTypeDraft.written(String word)
    : letter = word.length <= DutyType.maxLetterLength ? word : '',
      name = word.length > 1 && word.length <= DutyType.maxNameLength
          ? word
          : '';

  DutyTypeDraft.of(DutyType type)
    : letter = type.letter,
      // Nobody has named a letter that came in from elsewhere.
      name = type.kind == DutyKind.unknown ? '' : type.name,
      _kind = type.kind == DutyKind.unknown ? null : type.kind,
      start = type.startMinute,
      end = type.endMinute,
      leaveQuarters = type.leaveQuarters,
      sleepLeaveNights = type.sleepLeaveNights,
      countsWholeStandby = type.countsWholeStandby,
      color = type.color,
      _type = type;

  String letter = '';
  String name = '';
  DutyKind? _kind;
  int? start;
  int? end;
  int leaveQuarters = 4;
  int? sleepLeaveNights;
  bool countsWholeStandby = false;

  /// Null for the one of its kind.
  String? color;

  /// What is being changed, null for a new duty.
  DutyType? _type;

  static const ideas = <DutyTypeIdea>[
    (
      letter: 'D12',
      name: '12시간 데이',
      kind: DutyKind.day,
      start: 7 * 60,
      end: 19 * 60,
      leaveQuarters: 0,
    ),
    (
      letter: 'N12',
      name: '12시간 나이트',
      kind: DutyKind.night,
      start: 19 * 60,
      end: 7 * 60,
      leaveQuarters: 0,
    ),
    (
      letter: 'DE',
      name: '더블 근무',
      kind: DutyKind.day,
      start: 7 * 60,
      end: 23 * 60,
      leaveQuarters: 0,
    ),
    (
      letter: '콜',
      name: '콜 대기',
      kind: DutyKind.call,
      start: 18 * 60,
      end: 8 * 60,
      leaveQuarters: 0,
    ),
    (
      letter: '반반',
      name: '반반차',
      kind: DutyKind.leave,
      start: null,
      end: null,
      leaveQuarters: 1,
    ),
    (
      letter: '경',
      name: '경조휴가',
      kind: DutyKind.leave,
      start: null,
      end: null,
      leaveQuarters: 0,
    ),
    (
      letter: '보',
      name: '보건휴가',
      kind: DutyKind.leave,
      start: null,
      end: null,
      leaveQuarters: 0,
    ),
  ];

  /// The hours most duties of a kind have.
  static (int, int)? usualHours(DutyKind kind) => switch (kind) {
    DutyKind.day => (7 * 60, 15 * 60),
    DutyKind.evening => (15 * 60, 23 * 60),
    DutyKind.night => (23 * 60, 7 * 60),
    DutyKind.education => (9 * 60, 17 * 60),
    DutyKind.call => (18 * 60, 8 * 60),
    _ => null,
  };

  DutyKind? get kind => _kind;

  /// Brings along the hours usual for it, unless others were written down.
  set kind(DutyKind? next) {
    final before = _kind == null ? null : usualHours(_kind!);
    final untouched = start == null || end == null || (start, end) == before;
    _kind = next;
    if (next == null || !untouched) return;
    if (usualHours(next) case (final from, final to)) {
      start = from;
      end = to;
    }
  }

  void fill(DutyTypeIdea idea) {
    letter = idea.letter;
    name = idea.name;
    _kind = idea.kind;
    start = idea.start;
    end = idea.end;
    leaveQuarters = idea.leaveQuarters;
  }

  bool get hasHours => _kind?.hasHours ?? false;

  /// How long it lasts, null while a time is missing.
  int? get length => switch ((start, end)) {
    (final start?, final end?) when start != end => DutyType.spanLength(
      start,
      end,
    ),
    _ => null,
  };

  /// What keeps it from being saved among the duties of [roster], and where.
  (DutyTypeField, String)? problemIn(DutyRoster roster) {
    final letter = this.letter.trim();
    if (letter.isEmpty) {
      return (DutyTypeField.letter, '근무표에 적힌 글자를 넣어주세요');
    }
    for (final other in roster.types.values) {
      if (other.id != _type?.id && other.letter == letter) {
        return (DutyTypeField.letter, "'${other.name}'에서 이미 쓰는 글자예요");
      }
    }
    if (name.trim().isEmpty) return (DutyTypeField.name, '이름을 넣어주세요');
    if (_kind == null) return (DutyTypeField.kind, '어떤 근무인지 골라주세요');
    if (hasHours) {
      if (start == null || end == null) {
        return (DutyTypeField.times, '시각을 07:00처럼 넣어주세요');
      }
      if (start == end) return (DutyTypeField.times, '시작과 끝 시각이 같아요');
    }
    return null;
  }

  /// The duty as written, once nothing is wrong with it.
  DutyType toType(String id) => DutyType(
    id: id,
    letter: letter.trim(),
    name: name.trim(),
    kind: _kind!,
    startMinute: hasHours ? start : null,
    endMinute: hasHours ? end : null,
    leaveQuarters: _kind == DutyKind.leave ? leaveQuarters : 0,
    sleepLeaveNights: _kind == DutyKind.leave ? sleepLeaveNights : null,
    emergencyOff: _kind == DutyKind.off && (_type?.emergencyOff ?? false),
    countsWholeStandby: _kind == DutyKind.call && countsWholeStandby,
    archived: _type?.archived ?? false,
    sortOrder: _type?.sortOrder ?? 0,
    color: color,
  );
}
