import 'package:duty_it/app/core/decor/given_names.dart';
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
    for (final (pattern, isName) in _names) {
      for (final match in pattern.allMatches(text)) {
        final word = match[1]!;
        if (!isName(word)) continue;
        final start = match.start + match[0]!.lastIndexOf(word);
        add(start, start + word.length, PatientClue.name);
      }
    }
    // Whoever was called by name once is meant wherever it stands.
    for (final (:start, :end, :clue) in [...found]) {
      if (clue != PatientClue.name || end - start < 3) continue;
      for (final match in text.substring(start, end).allMatches(text)) {
        add(match.start, match.end, clue);
      }
    }
    return PatientWords._(text, found);
  }

  final String text;
  final List<_Clue> _found;

  bool get isEmpty => _found.isEmpty;

  /// What was found, in the order it stands in the text; each only once.
  List<String> get words => {
    for (final (:start, :end, clue: _)
        in _found.toList()..sort((a, b) => a.start.compareTo(b.start)))
      text.substring(start, end),
  }.toList();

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

  /// Whether something was covered in the text before, in one of the ways
  /// [covered] does.
  static bool isCovered(String text) => _coveredBefore.hasMatch(text);

  static const _cover = '○';
  static final _digit = RegExp(r'\d');
  static final _coveredBefore = RegExp(
    r'(?<![가-힣])[가-힣]○{1,3}(?![○×xX])|(?<!○)○{3,4}\s?호|○{6,}|'
    r'○{2,4}\s?년\s?○|○{4}[./-]',
  );

  // ---------- Numbers ----------

  static final _numbers = [
    (RegExp(r'\d{6}\s?-?\s?[1-4]\d{6}'), PatientClue.residentNumber),
    // The year alone tells no more than how old somebody is.
    (
      RegExp(
        r'생년월일\s?:?\s?(?:[\d./-]{6,10}|'
        '$_date)|$_date'
        r'\s?생(?![가-힣])',
      ),
      PatientClue.birthDate,
    ),
    // Laws and notices are numbered, too: '제2026-123호'. And there is more
    // that begins with '호': '2027 호주'.
    (
      RegExp(
        r'(?<!\d|제\s?|\d{4}\s?-\s?|'
        '$_otherRooms'
        r'\s?)\d{3,4}(?:호(?![주텔출흡선봉])|\s호(?![가-힣])|\s호(?=[실에]))(?!\s?'
        '$_otherRooms)',
      ),
      PatientClue.room,
    ),
    // So much of something is no number of somebody's, '3000000원', nor is a
    // round sum or one of these days: '45000000', '260102'.
    (
      RegExp(
        r'(?<!\d|(?:공고|접수|문서|주문)\s?번호\s?:?\s?|'
        '$_money'
        r'[은는이가을도만총약로]{0,2}\s?:?\s?)'
        r'(?!\d+0000(?!\d)|(?:20)?(?:2[4-9]|3[0-5])(?:0[1-9]|1[0-2])'
        r'(?:0[1-9]|[12]\d|3[01])(?!\d))'
        r'\d{6,10}(?!\d|[명개회만억]|\s?원(?![무장내외인])|\s?단위|'
        r'\s?(?:IU|U|units?|mL|ml|cc|mg|mcg|kg|g)(?![a-zA-Z]))',
      ),
      PatientClue.recordNumber,
    ),
  ];

  static const _date = r'(?:19|20)?\d{2}\s?년\s?\d{1,2}\s?월\s?\d{1,2}\s?일';

  static const _otherRooms = '(?:강의실|세미나실|회의실|교육장|교육실|실습실|강당|교실|기숙사|숙소|관)';

  static const _money =
      '(?:연봉|월급|(?<!의료)급여|기본급|세전|세후|실수령|수당|상여금|퇴직금|시급|'
      '일당|보증금|월세|전세|대출|학자금|장학금|등록금|지원금|회비|수강료|교육비|비용|'
      '가격|금액|예산|보험료)';

  // ---------- Names ----------

  /// Where a name stands, and what is taken for one there.
  static final _names = [
    // Before what people are called by hardly anything else stands.
    (
      RegExp(
        '$_start([가-힣]{2,4}?)'
        r'\s?(?:님|씨|할머니|할아버지|어르신)',
      ),
      _mayBeName,
    ),
    // Nor does it before 'F/82' or '(82세)'.
    (
      RegExp(
        '$_start([가-힣]{3,4}?)'
        r'(?:[\s(/,·]{0,2}(?:[MF]\s?/\s?\d{2}|\d{2}\s?/\s?[MF])|'
        r'\s?\((?:만\s?)?\d{1,3}\s?세(?!대|트))',
      ),
      _mayBeName,
    ),
    // Before '환자' or an age stands something else far more often.
    (
      RegExp(
        '$_start([가-힣]{3,4}?)'
        r'(?:\s?(?:환자|환아|환우|대상자|산모|아기)|'
        r'[\s/,·]{0,2}(?:만\s?)?\d{1,3}\s?세(?!대|트))',
      ),
      _isName,
    ),
    (
      RegExp(
        r'(?:환자|환아|환우|대상자|산모)(?:명|분|\s?이름|\s?성명)?[은는이가]?\s?:?\s?'
        r'([가-힣]{3,4})(?![가-힣])',
      ),
      _isName,
    ),
  ];

  /// The start of a word. The number of a room may stand right before it.
  static const _start = '(?<![가-힣]|[가-힣]호)호?';

  /// Whether [word] is a name in full that somebody has.
  static bool _isName(String word) =>
      isGivenName(_givenIn(word, _familyNames)) &&
      !_nouns.contains(word) &&
      !_phrases.contains(word);

  /// Whether [word] could be one, be it short or rare.
  static bool _mayBeName(String word) {
    if (_nouns.contains(word) || _titles.hasMatch(word)) return false;
    final given = _givenIn(word, '$_familyNames$_rareFamilyNames');
    return isGivenName(given) ||
        _shortNames.contains(given) ||
        soundsLikeGivenName(given) && !_nounEndings.contains(given[1]);
  }

  /// What follows the family name in [word].
  static String _givenIn(String word, String families) {
    if (word.length > 2 && _longFamilyNames.contains(word.substring(0, 2))) {
      return word.substring(2);
    }
    return families.contains(word[0]) ? word.substring(1) : '';
  }

  static const _longFamilyNames = {'남궁', '황보', '제갈', '선우', '독고', '사공', '서문'};
  static const _familyNames =
      '김이박최정강조윤장임한오서신권황안송류전홍고문양손배백허유남심노하곽성차주우구민진나지엄채원천방공현함';
  static const _rareFamilyNames = '변염여추도소석선설마길연위표명기반왕금옥육인맹제모탁국어은편용예봉경';

  /// Given names of one syllable.
  static final _shortNames = {
    ...'건걸결겸경관광구권규균근단담란령록린명문민범별빈산석선설섭솔송수숙순슬식신실심엽영예옥완'.split(''),
    ...'용욱운웅원윤율은익인일정준중진찬창철탁택표필한헌혁현협형호홍환훈휘희'.split(''),
  };

  /// Those who work there are no patients: '박선생님', '이교수님'.
  static final _titles = RegExp('(?:선생|교수|조교|실장|원장|주임|대리|대표|수간)\$');

  /// Many nouns end like this: '연구원', '구매자'.
  static const _nounEndings = '원인자민주생관병식금용성기화의이은도';

  /// What sounds like a name in full, and is none.
  static final _nouns = {
    ..._list('이용자 고용자 채용자 임용자 노동자 이민자 이수자 전수자 우수자 강연자 공연자 신청자 구인자'),
    ..._list('전임자 신임자 장애자 노숙자 임종자 양성자 공상자 이상자 배신자 이주민 이재민 현지인 유태인'),
    ..._list('구성원 조리원 방호원 고시원 임원진 고용주 안정화 최소화 정상화 양성화 이원화 정상아 남성용'),
    ..._list('성인용 노인용 이동용 이미용 정상식 이동식 전동식 유동식 고정식 고형식 구강식 성인식 노인성'),
    ..._list('심인성 신인성 조현성 유효성 이동성 전문성 지용성 유용성 성인기 임종기 안정기 성장기 전성기'),
    ..._list('하한선 전환형 문진표 이미지 이용권 성홍열 유원지 노인정 이태원 유성구 권선구 신길동 양재동'),
    ..._list('채용일 임용일 지정일 현충일 이주일 지난주'),
    // Short ones, of what stands before '님' or '어르신':
    ..._list('이용 신규 고령 노인 성인 지인 주인 장인 애인 신인 연인 조원 임원 위원 방문 전문 신환 지역'),
    ..._list('주민 고운 공식 정식 전원 정원 민원 지원 공원 정신 임신 현재'),
  };

  /// The same of words with something added to them, that nobody is called by.
  static final _phrases = {
    ..._list('남성은 양성은 구성은 조성은 이상은 정상은 임상은 손상은 안정은 진정은 지정은 고정은 조정은'),
    ..._list('배정은 공정은 신경은 안경은 배경은 이동은 전동은 남성만 양성만 이상만 지원만 채용만 임용만'),
    ..._list('이용만 유형만 안정만 남성도 양성도 이상도 유형도 신경도 이상일 이하일 문제일 채용중 이용중'),
    ..._list('지원중 이동한 전동한 강인한 구성한 조성한 정해진 전해진 심해진 강해진 안정인 심하나 정보라'),
  };

  static List<String> _list(String words) => words.split(' ');
}

typedef _Clue = ({int start, int end, PatientClue clue});
