import 'package:flutter/foundation.dart';

/// What in a text could tell who a patient is.
enum PatientClue {
  residentNumber('주민번호'),
  birthDate('생년월일'),
  room('병실 호수'),
  recordNumber('등록번호'),
  name('이름');

  const PatientClue(this.label);

  final String label;
}

/// Looks for words that could tell who a patient is, in what somebody writes
/// down. The text is only looked at on this phone; nothing is learned from it
/// or sent anywhere.
@immutable
class PatientWords {
  const PatientWords._(this.text, this._found);

  factory PatientWords.of(String text) {
    final found = <_Clue>[];
    void add(int start, int end, PatientClue clue) {
      // The first to find a place says what it is.
      if (found.any((each) => start < each.end && end > each.start)) return;
      found.add((start: start, end: end, clue: clue));
    }

    for (final (pattern, clue) in _numbers) {
      for (final match in pattern.allMatches(text)) {
        add(match.start, match.end, clue);
      }
    }
    for (final match in _address.allMatches(text)) {
      for (final length in const [3, 2]) {
        final start = match.start - length;
        if (start < 0) continue;
        final name = text.substring(start, match.start);
        if (!_isName(name)) continue;
        add(start, match.start, PatientClue.name);
        break;
      }
    }
    return PatientWords._(text, found);
  }

  final String text;
  final List<_Clue> _found;

  bool get isEmpty => _found.isEmpty;

  /// How many of each there are, in the order they are looked for.
  Map<PatientClue, int> get counts => {
    for (final clue in PatientClue.values)
      if (_found.where((each) => each.clue == clue).length case final count
          when count > 0)
        clue: count,
  };

  /// '이름 1개 · 병실 호수 1개'.
  String get summary => [
    for (final MapEntry(key: clue, value: count) in counts.entries)
      '${clue.label} $count개',
  ].join(' · ');

  /// The text without them: of a name its first letter stays, and of numbers
  /// what was between the digits.
  String get covered {
    var covered = text;
    for (final (:start, :end, :clue) in _found) {
      final word = text.substring(start, end);
      covered = covered.replaceRange(
        start,
        end,
        clue == PatientClue.name
            ? word[0] + _cover * (word.length - 1)
            : word.replaceAll(_digit, _cover),
      );
    }
    return covered;
  }

  static const _cover = '○';
  static final _digit = RegExp(r'\d');

  static final _numbers = [
    (RegExp(r'\d{6}\s?-?\s?[1-4]\d{6}'), PatientClue.residentNumber),
    (
      RegExp(r'(\d{2}|(?:19|20)\d{2})\s?년생|생년월일\s?:?\s?[\d./-]{6,10}'),
      PatientClue.birthDate,
    ),
    (RegExp(r'(?<!\d)\d{3,4}\s?호'), PatientClue.room),
    (RegExp(r'(?<!\d)\d{6,10}(?!\d)'), PatientClue.recordNumber),
  ];

  /// What people are called by after their name.
  static final _address = RegExp(r'\s?(님|씨|환자|환아|할머니|할아버지|어르신)');
  static final _korean = RegExp(r'^[가-힣]+$');

  static bool _isName(String word) =>
      _korean.hasMatch(word) &&
      _familyNames.contains(word[0]) &&
      !_notNames.hasMatch(word);

  static const _familyNames =
      '김이박최정강조윤장임한오서신권황안송류전홍고문양손배백허유남심노하곽성차주우구민진나지엄채원천방공현함변염여추도소석'
      '선설마길연위표명기반왕금옥육인맹제모탁국어은편용예봉경';

  /// Words of the ward that start like a name.
  static final _notNames = RegExp(
    '^(선생|교수|선배|간호|수간|원장|팀장|과장|부장|실장|친구|엄마|아빠|언니|오빠|누나|형님|동생|고객|보호|주치|레지|'
    '인턴|담당|책임|주임|병동|환자|동기|후배|신규|프리|위험|우리|이번|이모|이분|오늘|오전|오후|어제|어린|남자|남편|여자|여사|'
    '모든|모두|소아|고령|고위|고혈|노인|전원|전동|전체|신환|신생|기사|기존|반장|조무|구급|성인|유아|지난|정신|마지|인계|경증|'
    '심장|심부|금식|임종|편마)',
  );
}

typedef _Clue = ({int start, int end, PatientClue clue});
