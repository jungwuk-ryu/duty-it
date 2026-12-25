import 'dart:math';

import 'package:duty_it/app/core/utils/job_text.dart';

enum JobCareerKind { anyone, newcomers, experienced, both }

/// Whom a posting takes by experience.
class JobCareer {
  const JobCareer(this.kind, {this.length, this.isPreferred = false});

  final JobCareerKind kind;

  /// The least it asks for: `3년`, `1년 6개월`.
  final String? length;

  /// Experience helps but is not needed ("우대").
  final bool isPreferred;

  bool get takesNewcomers => kind != JobCareerKind.experienced || isPreferred;

  /// `경력무관`, `신입·경력`, `경력 3년 이상`, `경력 1년 이상 우대`, in the
  /// words of the list's cards.
  String get label => switch (kind) {
    JobCareerKind.anyone => '경력무관',
    JobCareerKind.newcomers => '신입',
    JobCareerKind.both => '신입·경력',
    JobCareerKind.experienced => [
      '경력',
      ?length,
      if (length != null) '이상',
      if (isPreferred) '우대',
    ].join(' '),
  };

  static JobCareer? parse(String raw) {
    final rest = raw.replaceAll(RegExp(r'(?:경력\s*)?무관|관계\s*없음'), '');
    if (rest != raw) {
      // "경력, 무관" has a job for either.
      return JobCareer(
        rest.contains('경력') ? JobCareerKind.both : JobCareerKind.anyone,
      );
    }
    final isNew = raw.contains('신입');
    if (!raw.contains('경력')) {
      return isNew ? const JobCareer(JobCareerKind.newcomers) : null;
    }
    if (isNew) return const JobCareer(JobCareerKind.both);
    return JobCareer(
      JobCareerKind.experienced,
      length: _length(raw),
      isPreferred: raw.contains('우대'),
    );
  }

  /// The first length of time in [text], or the least of several to choose
  /// from: "분만실 경력 2년 이상 또는 NICU 경력 1년 이상".
  static String? _length(String text) {
    final lengths = [
      for (final match in RegExp(
        r'(?<!\d)(?:(\d{1,2})\s*년(?!제))?\s*(?:(\d{1,2})\s*개월)?',
      ).allMatches(text))
        if (match[0]!.trim().isNotEmpty)
          int.parse(match[1] ?? '0') * 12 + int.parse(match[2] ?? '0'),
    ];
    if (lengths.isEmpty) return null;
    final months = text.contains('또는') ? lengths.reduce(min) : lengths.first;
    return [
      if (months >= 12) '${months ~/ 12}년',
      if (months % 12 != 0) '${months % 12}개월',
    ].join(' ');
  }
}

/// What an applicant must have, and what helps.
class JobRequirements {
  const JobRequirements({
    this.career,
    this.careerOtherwise,
    this.education,
    this.required = const [],
    this.preferred = const [],
    this.requiredText,
    this.preferredText,
    this.perksText,
  });

  final JobCareer? career;

  /// The posting's own words, where they ask for experience that [career] does
  /// not need, or take newcomers that it turns away.
  final String? careerOtherwise;

  /// `학력무관`, `전문대졸 이상`, `4년제 대졸 이상`
  final String? education;

  final List<String> required;
  final List<String> preferred;

  /// The employer's own words, where they are too long to be a list.
  final String? requiredText;
  final String? preferredText;

  /// Benefits that were typed among the preferences.
  final String? perksText;

  /// Who can apply, in a sentence.
  String get headline {
    if (careerOtherwise != null) return '경력 조건은 확인이 필요해요';
    final length = career?.length;
    return switch (career?.kind) {
      JobCareerKind.anyone => '경력이 없어도 지원할 수 있어요',
      JobCareerKind.newcomers => '신입을 찾고 있어요',
      JobCareerKind.both => '신입도 경력도 지원할 수 있어요',
      JobCareerKind.experienced when career!.isPreferred => '경력이 있으면 더 좋아요',
      JobCareerKind.experienced when length != null => '경력 $length 이상이 필요해요',
      JobCareerKind.experienced => '경력자를 찾고 있어요',
      null => '이런 분을 찾고 있어요',
    };
  }

  bool get isEmpty =>
      required.isEmpty &&
      preferred.isEmpty &&
      requiredText == null &&
      preferredText == null &&
      careerOtherwise == null;

  static JobRequirements parse({
    String career = '',
    String education = '',
    String certificate = '',
    String major = '',
    String language = '',
    String computer = '',
    String preference = '',
    String otherPreference = '',
    String duties = '',
  }) {
    final (needs, helpsToo) = _apart(certificate);
    // A list with a tick for each would ask for all of what is any one of.
    final isText = JobText.isProse(needs) || _anyOf.hasMatch(needs);
    final (required, preferred) = isText
        ? (<String>[], <String>[])
        : _sort(needs, words: '$otherPreference\n$duties');
    final elsewhere = required.where(_elsewhere.hasMatch).toList();
    required.removeWhere(elsewhere.contains);
    final requiredText = isText
        ? JobText.block(needs)
        : elsewhere.isEmpty
        ? null
        : elsewhere.join('\n');

    // The words tell more than the field: "신입" may come with "임상경력 3년
    // 이상".
    var asksFor = JobCareer.parse(career);
    final asking = isText ? _careerIn(needs) : _careerForAll(required);
    if (asking != null &&
        asksFor?.length == null &&
        asksFor?.kind != JobCareerKind.both) {
      asksFor = JobCareer(JobCareerKind.experienced, length: asking);
    } else if (asksFor?.kind == JobCareerKind.experienced && asking == null) {
      final length = asksFor!.length;
      if (asksFor.isPreferred) {
        preferred.insert(0, length == null ? '경력' : '경력 $length 이상');
      } else if (length != null) {
        required.add(asksFor.label);
      } else if (requiredText == null &&
          !required.any((item) => item.contains('경력'))) {
        required.add('관련 경력');
      }
    }

    final schooling = _education(education);
    if (schooling != null && !schooling.endsWith('무관')) {
      required.add(schooling);
    }

    for (final match in RegExp(r'([^\s()]+)\s*(?=\(학과|$)').allMatches(major)) {
      preferred.add('${match[1]} 전공');
    }
    for (final item in JobText.items(language)) {
      preferred.add(
        item
            .replaceFirst('(상)', ' 고급')
            .replaceFirst('(중)', ' 중급')
            .replaceFirst('(하)', ' 초급'),
      );
    }
    final (programs, otherPrograms) = JobText.other(computer);
    for (final item in JobText.items(programs)) {
      preferred.add(_computer[item.split(RegExp(r'[\s(]')).first] ?? item);
    }
    preferred.addAll(JobText.items(otherPrograms));

    // In the employer's own words: what is too long for a list, and where to
    // look for more.
    final preferredText = <String>{};
    void prefer(String item, {bool isLine = false}) {
      final plain = item.replaceFirst(_moreElsewhere, '');
      if (_elsewhere.hasMatch(plain)) {
        // "하단 우대 내용 참조" is right below.
        if (!plain.contains(RegExp('하단|아래|상기'))) preferredText.add(plain);
        return;
      }
      final parts = isLine
          ? JobText.items(plain).map(_withoutPraise).toList()
          : const <String>[];
      // "취업지원대상자, 장애인", but not "복지시설, 요양시설 등 근무자".
      final isList = parts.every(
        (part) => part.length <= 20 && RegExp(r'[자증험력인민]$').hasMatch(part),
      );
      final said = _withoutPraise(plain);
      if (_isSentence.hasMatch(said)) {
        preferredText.add(plain);
      } else {
        preferred.addAll(isLine && isList ? parts : [said]);
      }
    }

    final alsoHelps = JobText.items(helpsToo, separators: ';\n');
    if (alsoHelps.length > 1) {
      preferredText.addAll([?JobText.block(helpsToo)]);
    } else {
      alsoHelps.forEach(prefer);
    }
    _items(preference).forEach(prefer);
    String? perksText;
    if (_isAboutPerks(otherPreference)) {
      perksText = JobText.block(otherPreference);
    } else if (JobText.isProse(otherPreference)) {
      preferredText.addAll([?JobText.block(otherPreference)]);
    } else {
      for (final line in JobText.items(
        _bySentence(otherPreference),
        separators: ';\n',
      )) {
        prefer(line, isLine: true);
      }
    }
    preferred.removeWhere(_noPreference.hasMatch);

    // "수술팀: 임상경력 3년 이상 필수" can stand among the preferences, and so
    // can the age limit or the licence itself.
    final needed = preferred
        .where(
          (item) =>
              item.endsWith('필수') ||
              _ageLimit.hasMatch(item) ||
              _nurseLicence.hasMatch(item) &&
                  !required.any((need) => need.contains('간호사')) &&
                  requiredText == null,
        )
        .toList();
    preferred.removeWhere(needed.contains);
    for (final item in needed) {
      required.insert(
        _nurseLicence.hasMatch(item) ? 0 : required.length,
        _named(item),
      );
    }

    // "신입" is what the job is called; who has worked before is welcome too.
    if (asksFor?.kind == JobCareerKind.newcomers &&
        preferred.any((item) => item.contains(RegExp('경력|근무.*경험')))) {
      asksFor = const JobCareer(JobCareerKind.both);
    }

    final must = {...required}..remove('');
    final helps = {...preferred}
      ..removeWhere(
        (item) => item.isEmpty || must.any((need) => _repeats(item, need)),
      );
    if ([...must, ...helps].any(RegExp(r'^경력 \d').hasMatch)) {
      helps.removeAll({'경력', '경력자', '관련 경력'});
    }
    if (helps.any((item) => item.contains('운전') && _core(item) != '운전')) {
      helps.removeWhere((item) => _core(item) == '운전');
    }
    if (_saysAgain(preferredText.join('\n'), helps)) helps.clear();
    return JobRequirements(
      career: asksFor,
      careerOtherwise: _otherwise(asksFor, duties.replaceAll('\r', '\n')),
      education: schooling,
      required: [
        ...must.where((item) => !_formality.hasMatch(item)),
        ...must.where(_formality.hasMatch),
      ],
      preferred: helps.toList(),
      requiredText: requiredText,
      preferredText: preferredText.isEmpty ? null : preferredText.join('\n'),
      perksText: perksText,
    );
  }

  /// "호스피스전문간호사, …, 3년 이상 경력 간호사 중 최소 1가지 기준"
  static final _anyOf = RegExp(
    r'중\s*(?:최소\s*|어느\s*)?(?:하나|한\s*가지|1\s*(?:가지|개|항목)|택\s*1)',
  );

  static String? _otherwise(JobCareer? career, String duties) {
    if (career == null || career.kind == JobCareerKind.both) return null;
    final matches = career.takesNewcomers
        ? [
            for (final match in _needsCareer.allMatches(duties))
              if (!_isAmongHelps(duties, match)) match,
          ]
        : _takesNewcomers.allMatches(duties).toList();
    if (matches.isEmpty) return null;
    // "경력 7년 이상" tells more than the "경력필수 사항" above it.
    final match = matches.firstWhere(
      (match) => match[0]!.contains(RegExp(r'\d')),
      orElse: () => matches.first,
    );
    return JobText.quote(duties, match);
  }

  /// "경력 1년이상", "3년 이상 경력직", "임상경험이 풍부한 자", but not "경력
  /// 1년 이상 우대" or "신입 / 경력 1년 이상"
  static final _needsCareer = RegExp(
    r'(?<!(?:신입|신규|무관)[^\n]*)(?:(?:'
    r'(?:경력|경험)\s*\(?\s*(?:최소\s*)?\d{1,2}\s*(?:년|개월)\s*이상|'
    r'\d{1,2}\s*(?:년|개월)\s*이상의?\s*(?:[가-힣]+\s*)?경력(?:자|직|\s*필))'
    r'(?![^\n]*(?:우대|선호|환영|협의|수당|경우))|'
    r'(?:경력|경험)이?\s*풍부(?![^\n]*(?:우대|선호|환영))|'
    r'경력(?:자|직)?\s*(?:필수|만\s*(?:지원|가능)))',
  );

  /// Whether [match] is in the list below an "우대사항" of [text], where
  /// "경력 1년 이상" only helps.
  static bool _isAmongHelps(String text, Match match) {
    var helps = false;
    for (final line in text.substring(0, match.start).split('\n')) {
      if (_heading.hasMatch(line)) helps = line.contains(RegExp(r'우\s*대'));
    }
    return helps;
  }

  /// "[자격요건]", "■ 근무조건", "4. 우 대 :"
  static final _heading = RegExp(
    r'^[^가-힣A-Za-z]*(?:우\s*대|자격|지원|응시|필수|모집|채용|담당|업무|근무|급여|'
    r'전형|제출|접수|복리|복지|혜택|문의|기타)[가-힣\s]{0,6}(?:[^가-힣\sA-Za-z0-9].{0,2})?$',
  );

  /// "신규 & 경력직", "신규 - 연봉 3,800만원", but not "신규 개원" or "센터장
  /// 경력 없어도 가능"
  static final _takesNewcomers = RegExp(
    r'신규\s*(?:간호사)?\s*(?:&|및|또는|[,/·-])\s*(?:경력|연봉|초봉)|'
    r'(?:신입|신졸|신규(?:\s*간호사)?|초보자?)\s*도?\s*(?:지원\s*)?(?:가능|환영)|'
    r'(?<!장\s?)경력\s*(?:무관|(?:이\s*)?없어도\s*(?:지원|가능|괜찮))',
  );

  /// [certificate] up to its own "[우대]" or "- 우대사항 :", and what follows.
  static (String needs, String helps) _apart(String certificate) {
    final headings = _helpsHeading.allMatches(certificate).toList();
    if (headings.length != 1) return (certificate, '');
    final helps = certificate.substring(headings.single.end);
    // What another of the jobs needs can come after it.
    if (RegExp(r'필수|자격|^\s*\d+[.)]', multiLine: true).hasMatch(helps)) {
      return (certificate, '');
    }
    return (certificate.substring(0, headings.single.start), helps);
  }

  static final _helpsHeading = RegExp(
    r'^[\s\-–•·∙ㆍ○◦●□ㅁ■▪※★☆◆◇▶▷>\[<(【『「]*우대\s*(?:사항|조건|요건)?'
    r'\s*(?:[\])>】』」:：]+|$)',
    multiLine: true,
  );

  /// "채용공고문 참조" says where to look, not what one needs.
  static final _elsewhere = RegExp(
    r'(?:참조|참고|확인)\s*(?:(?:하시기|하여\s*주시기|해\s*주시기)?\s*'
    r'(?:바람|바랍니다)|요망|필요|하세요|해\s*주세요)?$',
  );

  /// "장애인(보다 자세한 내용은 첨부파일의 공고문을 참조)"
  static final _moreElsewhere = RegExp(
    r'\s*[(*※]\s*(?:보다\s*)?(?:자세한|상세한?)[^()]*(?:참조|참고|확인)[^()]*\)?$',
  );

  static final _isSentence = RegExp(r'(?:니다|[아어해예세]요|같아요|되요)$');

  /// "신규 가능", "지원문의: 02-000-0000", "공통"
  static final _noPreference = RegExp(
    r'^(?:신[규입]\S*\s*(?:지원\s*)?가능|공통|기타)$|문의\s*[:：]',
  );
  static final _ageLimit = RegExp(r'만\s?\d{2}세\s*미만');
  static final _nurseLicence = RegExp(
    r'^(?:지정된\s*)?간호사\s*(?:국가\s*)?(?:(?:면허|자격)증?\s*)?'
    r'(?:(?:,|또는|및)\s*간호조무사\s*)?(?:면허|자격|등록)증?'
    r'\s*(?:소지자?|보유자?|취득자?)?$',
  );

  /// Whether [help] only says again what [need] asks for: "운전면허증" beside
  /// "자동차운전면허 1종 보통", "간호사 자격증 소지" beside "간호사 면허".
  static bool _repeats(String help, String need) {
    final core = _core(help);
    final needed = _core(need);
    return core == needed ||
        const {'운전', '차량'}.contains(core) && needed.contains(core) ||
        _nurseLicence.hasMatch(help) &&
            (need == '간호사 면허' ||
                need.contains('간호조무사') && help.contains('간호조무사'));
  }

  /// Whether [text] says all of [items] again, some of them too long to scan:
  /// "국가유공자 등 예우 및 지원에 관한 법률 제29조에 의한 취업지원대상자".
  static bool _saysAgain(String text, Set<String> items) {
    String letters(String text) =>
        text.replaceAll(RegExp(r'[^가-힣A-Za-z0-9]'), '');
    final said = letters(text);
    return items.any((item) => item.length > 30) &&
        items.every(
          (item) =>
              said.contains(letters(item.replaceFirst(RegExp(r'^공통\s*:'), ''))),
        );
  }

  static String _core(String item) => item
      .replaceAll(RegExp(r'\s|자동차|면허|자격|증|소지자?|보유자?|이상|준수|필수'), '')
      .replaceAll('자차', '차량');

  /// What only some of a posting's jobs ask for: "수술팀은 임상경력 3년 이상",
  /// "신경외과 전담간호사: …".
  static final _forSome = RegExp(
    r'^[^:,;(\d]{0,24}(?:팀|실|직|파트|병동|센터|과|PA|SA|[가-힣]\s?간호사|구조사)'
    r'\s*(?::|[은는]\s)',
  );

  static String _bySentence(String text) =>
      text.replaceAll(RegExp(r'(?<=[가-힣)])\.[^\S\n]+(?=\S)'), '\n');

  /// The items of [text], with what it says of one of the jobs kept together.
  static List<String> _items(String text) {
    final lines = _bySentence(text)
        // "관련 부서, 진료협력센터 업무 경력자" is one item.
        .replaceAll(
          RegExp(r'(?<=부서|분야|시설|병원|기관)\s*,\s*(?=[^,\n]*(?:경력|경험|근무)자)'),
          '·',
        );
    final isByLine =
        _bulleted.allMatches(lines).length > 1 ||
        JobText.items(lines, separators: ';\n').any(_forSome.hasMatch);
    return JobText.items(lines, separators: isByLine ? ';\n' : ',;\n');
  }

  static final _bulleted = RegExp(r'^\s*[-–•·∙ㆍ○◦●□■▪※*]', multiLine: true);

  /// The least career that [required] asks of every nurse, or null when it
  /// asks it for some of the jobs.
  static String? _careerForAll(List<String> required) {
    final asking = [
      for (final item in required)
        if (item.contains(RegExp('경력|경험'))) item,
    ];
    // "관련 경력 2년 이상(간호사는 종합병원급 이상 경력 1년 이상 필요)"
    final forNurses = RegExp(r'(?<![가-힣])간호사는\s([^,)]*경력[^,)]*)')
        .firstMatch(asking.join('\n'));
    if (forNurses != null) return JobCareer._length(forNurses[1]!);

    final lengths = asking.map(JobCareer._length);
    if (!asking.any(_forSome.hasMatch)) return lengths.nonNulls.firstOrNull;
    return required.where(_forSome.hasMatch).length > 1 &&
            lengths.toSet().length == 1
        ? lengths.first
        : null;
  }

  /// The career that the long [terms] of an institution ask for, or null when
  /// they do so more than once or are about other trades too.
  static String? _careerIn(String terms) {
    if (_anyOf.hasMatch(terms) || _otherTrade.hasMatch(terms)) return null;
    final asked = [
      for (final line in terms.replaceAll('\r', '\n').split('\n'))
        if (line.contains(RegExp('경력|경험|근무|재직|종사')))
          for (final match in _atLeast.allMatches(line)) (line, match[0]!),
    ];
    if (asked.length != 1) return null;
    final (line, length) = asked.single;
    return line.contains(RegExp('경력|경험')) &&
            !line.contains(RegExp('우대|선호|가[산점]'))
        ? JobCareer._length(length)
        : null;
  }

  static final _atLeast = RegExp(
    r'(?<!\d)\d{1,2}\s*(?:년(?!제)(?:\s*\d{1,2}\s*개월)?|개월)\s*이상',
  );
  static final _otherTrade = RegExp(
    '조무사|보호사|치료사|병리사|방사선|영양사|약사|구조사|복지사|의사(?!소통)|'
    '전산|행정|사무|기술직|기능직',
  );

  /// What [certificate] asks for, and what it, or the rest of the posting in
  /// [words], only prefers.
  static (List<String>, List<String>) _sort(
    String certificate, {
    required String words,
  }) {
    final (ticked, typed) = JobText.other(certificate);
    final required = <String>[];
    final preferred = <String>[];
    final licences = <String>[];
    final others = _items(typed);
    // "영양사, 물리치료사, 작업치료사 우대" prefers all three.
    final prefersAll =
        others.length > 1 &&
        others.last.endsWith('우대') &&
        others.every(
          (item) => RegExp(r'^[가-힣]+사$').hasMatch(_withoutPraise(item)),
        );
    for (final item in [..._items(ticked), ...others]) {
      final plain = item
          .replaceAll(RegExp(r'\s*\(\s*(?:신입[^)]*가능|필수)\s*\)'), '')
          .replaceFirst(
            RegExp(r'^(?:[\[(<]필수[\])>]\s*|(?:면허|자격)증?\s*(?:필수)?\s*:\s*)'),
            '',
          )
          .replaceFirst(RegExp(r'(?<=^간호조무사)\s*가능$'), '')
          .trim();
      if (prefersAll && others.contains(item)) {
        preferred.add(_withoutPraise(plain));
      } else if (_licences.contains(plain)) {
        licences.add(plain);
      } else if (!_forSome.hasMatch(plain) && _asksNothing.hasMatch(plain)) {
        continue;
      } else if (plain.contains('우대')) {
        preferred.add(_withoutPraise(plain));
      } else if (!typed.contains('필수') &&
          _isOnlyPreferred(plain, words, isTyped: others.contains(item))) {
        preferred.add(_named(plain));
      } else {
        required.add(_named(plain));
      }
    }
    // A posting that takes nurses and nursing assistants takes either.
    if (licences.isNotEmpty) {
      final either = licences.toSet();
      required.insert(
        0,
        either.length == 1 ? _named(either.single) : either.join(' 또는 '),
      );
    }
    return (required, preferred);
  }

  /// "성별·나이 무관", "신규 및 경력 간호사", "아래를 모두 충족하는 자"
  static final _asksNothing = RegExp(
    r'무관$|무관[(\s]|제한\s*없음|해당\s*없음|신입.*가능|^(?:아래|다음).*충족|'
    r'^신[규입]\s*(?:및|또는|[,/·&])\s*경력(?:직|자)?\s*(?:간호사)?$',
  );

  /// Whether [words] prefer the licence [item] and nowhere ask for it. What
  /// was ticked from a list takes the licence's own name to undo.
  static bool _isOnlyPreferred(
    String item,
    String words, {
    required bool isTyped,
  }) {
    final name = item.contains('운전')
        ? (isTyped ? '운전' : '운전\\s*면허')
        : RegExp(r'^[가-힣]{3,}?(?=\s*(?:자격|면허)증?)').firstMatch(item)?[0];
    if (name == null || item.contains('간호')) return false;
    // "운전면허 소지 (차량 소지자 우대)" prefers a car.
    final lines = [
      for (final line in words.replaceAll('\r', '\n').split('\n'))
        if (line.contains(RegExp(name)))
          if (line.contains('필수'))
            line
          else
            line.replaceAll(RegExp(r'(?<=\s)\([^)]*\)'), ''),
    ];
    return lines.any((line) => line.contains('우대')) &&
        !lines.any((line) => line.contains('필수'));
  }

  static const _licences = {
    '간호사',
    '간호조무사',
    '조산사',
    '요양보호사',
    '요양보호사1급',
    '사회복지사',
    '응급구조사',
    '물리치료사',
    '작업치료사',
    '영양사',
    '미용사(피부)',
    '정신건강간호사',
    '산업위생관리기사',
  };

  static const _computer = {
    '문서작성': '워드 등 문서 작성',
    '표계산': '엑셀 등 표 계산',
    '프레젠테이션': '프레젠테이션 프로그램',
    '회계프로그램': '회계 프로그램',
  };

  static const _spaced = {
    '차량소지자': '차량 소지자',
    '고용촉진장려금대상자': '고용촉진장려금 대상자',
    '보훈취업지원대상자': '보훈 취업지원 대상자',
  };

  /// What every hospital has to ask, and nearly everyone has.
  static final _formality = RegExp(r'결격|병역|군필|정년|만\s?60세');

  static bool _isAboutPerks(String text) {
    final lines = JobText.items(text, separators: ';\n');
    final perks = lines.where(
      (line) => _perk.hasMatch(line) && !_quality.hasMatch(line),
    );
    return perks.isNotEmpty && perks.length * 2 >= lines.length;
  }

  static final _perk = RegExp(
    '지원|수당|포상|휴가|상여|기숙사|통근|출퇴근|유류비|복지|감면|식사|제공|지급|경조|'
    '휴양|상조회|생일|동호회',
  );
  static final _quality = RegExp(
    '경력|경험|자격|면허|우대|가능|대상|소지|능력|업무|문의|증명|확인|인정|'
    '가산|신입|전형|응시|졸업|정년|국가유공자|사회복지사',
  );

  /// "간호사 면허증 소지자" → "간호사 면허"
  static String _named(String item) {
    final plain = item
        .replaceFirst(RegExp(r'\s*필수$'), '')
        .replaceFirst(RegExp(r'자동차운전면허(?=[12]종)'), '자동차운전면허 ')
        .replaceFirst(RegExp(r'(?<=종)(?=보통)'), ' ')
        .trim();
    return switch (RegExp(
      r'^(간호사|간호조무사|간호(?=\s?면허))\s*(?:국가\s*)?(?:면허|자격)?증?\s*'
      r'(?:소지자?|보유자?|취득자)?(?:\s*필요)?$',
    ).firstMatch(plain)?[1]) {
      '간호조무사' => '간호조무사 자격',
      '간호사' || '간호' => '간호사 면허',
      _ => plain,
    };
  }

  /// "요양병원 근무자 우대" → "요양병원 근무자"
  static String _withoutPraise(String item) {
    final plain = item
        .replaceFirst(RegExp(r'^우대\s*(?:사항|조건)\s*(?::\s*|$)'), '')
        .replaceAll(RegExp(r'\s*\(\s*우대\s*\)'), '')
        .replaceFirst(
          RegExp(
            r'(?:은|는)?\s*(?:관[계련]\s*법(?:령|률)?에\s*'
            r'(?:의거(?:하여)?|의해|의하여|따라)\s*)?'
            r'(?:채용\s*시\s*)?(?:특별\s*)?우대\s*(?:함|합니다)?(?=$|\()',
          ),
          '',
        )
        // "간호사 자격증 및 경력": the licence is no preference.
        .replaceFirst(
          RegExp(r'^간호사\s*(?:면허|자격)증?\s*(?:및|또는)\s*(?=(?:관련\s*)?경력$)'),
          '',
        )
        .replaceFirst(RegExp(r'(?<!.).*해당\s*없음$'), '')
        .trim();
    return _spaced[plain] ?? plain;
  }

  static String? _education(String raw) {
    final text = JobText.clean(raw);
    if (RegExp(r'학력\s*무관|^$').hasMatch(text)) {
      return raw.contains('무관') ? '학력무관' : null;
    }
    for (final (word, level) in const [
      ('고졸', '고졸'),
      ('대졸(2~3년)', '전문대졸'),
      ('전문학사', '전문대졸'),
      ('대졸(4년)', '4년제 대졸'),
      ('학사', '4년제 대졸'),
      ('석사', '석사'),
      ('박사', '박사'),
    ]) {
      if (text.contains(word)) return '$level 이상';
    }
    return text;
  }
}
