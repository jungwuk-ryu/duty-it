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
    for (final match in _addressed.allMatches(text)) {
      final word = match[1]!;
      if (_isName(word, address: match[2])) {
        final start = match.start + match[0]!.indexOf(word);
        add(start, start + word.length, PatientClue.name);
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
    r'○{2,4}\s?년생|○{4}[./-]',
  );

  static final _numbers = [
    (RegExp(r'\d{6}\s?-?\s?[1-4]\d{6}'), PatientClue.residentNumber),
    (
      RegExp(r'(\d{2}|(?:19|20)\d{2})\s?년생|생년월일\s?:?\s?[\d./-]{6,10}'),
      PatientClue.birthDate,
    ),
    // Laws and notices are numbered, too: '제2026-123호'.
    (RegExp(r'(?<!\d|제\s?|제\s?\d{2,4}\s?-\s?)\d{3,4}\s?호'), PatientClue.room),
    // So much of something is no number of somebody's: '3000000원'.
    (
      RegExp(
        r'(?<!\d)\d{6,10}(?!\d|[명개회만억]|\s?원(?![무장내외인])|\s?단위|'
        r'\s?(?:IU|U|units?|mL|ml|cc|mg|mcg|kg|g)(?![a-zA-Z]))',
      ),
      PatientClue.recordNumber,
    ),
  ];

  // ---------- Names ----------

  /// A whole word, and after it what people are called by or how old they are.
  /// The number of a room may stand right before it.
  static final _addressed = RegExp(
    '(?<![가-힣]|[가-힣]호)호?([가-힣]{2,4}?)(?:'
    r'\s?(님|씨|환자|환아|환우|대상자|산모|아기|할머니|할아버지|어르신)|'
    r'[\s(/,·]{0,2}(?:\d{1,3}\s?세(?!대|트)|[MF]\s?/\s?\d{2}|\d{2}\s?/\s?[MF]))',
  );

  static bool _isName(String word, {required String? address}) {
    if (_isWord(word)) return false;
    final isLong = _longFamilyNames.hasMatch(word);
    // Before '환자' and the like stands what somebody has far more often than
    // what they are called, so that a rare name is taken for none there.
    final isFamily =
        isLong ||
        _familyNames.contains(word[0]) ||
        _rareFamilyNames.contains(word[0]) && _afterNames.contains(address);
    final given = word.substring(isLong ? 2 : 1);
    return isFamily &&
        given.length <= 2 &&
        given.split('').every(_nameSyllables.contains);
  }

  static const _afterNames = {'님', '씨', '할머니', '할아버지', '어르신'};

  static final _longFamilyNames = RegExp('^(남궁|황보|제갈|선우|독고|사공|서문)..?\$');
  static const _familyNames =
      '김이박최정강조윤장임한오서신권황안송류전홍고문양손배백허유남심노하곽성차주우구민진나지엄채원천방공현함';
  static const _rareFamilyNames = '변염여추도소석선설마길연위표명기반왕금옥육인맹제모탁국어은편용예봉경';

  /// What given names are made of. Most words are not.
  static const _nameSyllables =
      '가갑강건걸겸경계고곤관광교구국군권귀규균근금기길나낙난남녀년노늘다단달담대덕도돈돌동두득들라락란람랑래량려련령례'
      '로록롬룡루류륜률름리린림마막만말매명모목묘무묵문미민배범벽별병보복봄봉분비빈빛산삼상새샘서석선설섭성세소솔솜송수숙'
      '순슬승시식신실심아안애야양언업여연열엽영예오옥온올완요용우욱운울웅원월위유윤율은을의이익인일임자장재점정제조종주준중'
      '지직진찬창채천철청초춘출충치칠탁태택판팔평표풍필하학한해행향헌혁현협형혜호홍화환황회효후훈휘흔흠흥희끝꽃';

  /// Whether it only looks like a name.
  static bool _isWord(String word) =>
      _words.contains(word) ||
      // '고령의', '임신한'
      word.length == 3 &&
          (word.endsWith('의') || word.endsWith('한')) &&
          _words.contains(word.substring(0, 2)) ||
      _titles.hasMatch(word);

  /// Those who work there are no patients: '박선생님', '이교수님'.
  static final _titles = RegExp('(선생|교수|조교|실장|원장|주임|대리|대표|수간)\$');

  static final _words = {
    // What patients have, what is done with them and how they are:
    ..._split('이동 이명 이상 이송 이식 이완 이전 이중 이차 이행 박리 정상 정신 정지 정형 정기 정규'),
    ..._split('정서 강직 조기 조루 조산 조영 조영제 조현 조현병 장기 장루 장마비 장애 임신 임신중 임상'),
    ..._split('임시 임의 임종 오심 오한 오진 신경 신경계 신경성 신인성 신장 신규 신환 신생아 황달 안구'),
    ..._split('안면 안전 안정 안심 전기 전담 전동 전두엽 전문 전신 전실 전원 전이 전일 전치 홍조 고령'),
    ..._split('고산병 고열 고위 고위험 고정 고환 문의 문제 문진 양성 양수 양안 양하지 양호 손목 손상'),
    ..._split('백선 백신 백일해 백내장 허리 유도 유산 유선 유아 유전 유지 유지중 유치 유행 심근 심리'),
    ..._split('심실 심인성 심장 심전도 심정지 노령 노숙 노숙자 노안 노화 노환 하지 성병 성인 성장 성형'),
    ..._split('성홍열 주기 주의 우울 우상지 우하지 우회 구강 구루병 구순 나병 민원 진균 진단 진상 진성'),
    ..._split('진정 진행 진행중 지방종 지병 지속 지연 지정 원인 원형 천명 천식 천자 방광 방문 방사선'),
    ..._split('방수 방실 공복 공황 현훈 선천 설태 연하 위장 편도 용종 경도 이동중 이송중'),
    // When, which and of what kind:
    ..._split('이미 이제 이후 최근 최고 최고령 최대 최초 정오 오늘 오래 오신 오전 오후 조금 전주 주로'),
    ..._split('주말 주산기 주어진 주요 주위 우리 우선 우수 원래 나중 지금 지난 지난주 방금 현재 하루'),
    ..._split('서울 강남 강북 강동 강서 한국 지방 지역 고마운 고운 남은 심심 심한 강한 강인한 편안 편한'),
    ..._split('정해진 조용한 한가한 노련한 유명 유별난 유순한 유일 성실 진지 원만한 원하신 위중한 연로한'),
    ..._split('소중한 예민한 마지막'),
    // Who and where, but nobody's name:
    ..._split('이름 남녀 남성 남아 남자 여성 여아 여자 노년 노모 노인 노인정 성도 주인 지인 조원 조장'),
    ..._split('하나 고모 이모 엄마 장모 장인 장로 도련 제수 임금 공주 기장 반장 선배 장애인 전문의 주치의'),
    ..._split('고령자 고령인 고시원 고아원 구청 양로원 유치원 한의 한의원'),
  };

  static List<String> _split(String line) => line.split(' ');
}

typedef _Clue = ({int start, int end, PatientClue clue});
