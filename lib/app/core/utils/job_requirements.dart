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
    this.education,
    this.required = const [],
    this.preferred = const [],
    this.requiredText,
    this.preferredText,
    this.perksText,
  });

  final JobCareer? career;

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
      preferredText == null;

  static JobRequirements parse({
    String career = '',
    String education = '',
    String certificate = '',
    String major = '',
    String language = '',
    String computer = '',
    String preference = '',
    String otherPreference = '',
  }) {
    // A list with a tick for each would ask for all of what is any one of.
    final isText = JobText.isProse(certificate) || _anyOf.hasMatch(certificate);
    final (required, preferred) = isText
        ? (<String>[], <String>[])
        : _sort(certificate);
    final requiredText = isText ? JobText.block(certificate) : null;

    // The words tell more than the field: "신입" may come with "임상경력 3년
    // 이상".
    var asksFor = JobCareer.parse(career);
    final asking = _careerForAll(required);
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
    preferred
      ..addAll(JobText.items(otherPrograms))
      ..addAll(_items(preference).map(_withoutPraise));

    String? preferredText;
    String? perksText;
    if (_isAboutPerks(otherPreference)) {
      perksText = JobText.block(otherPreference);
    } else if (JobText.isProse(otherPreference)) {
      preferredText = JobText.block(otherPreference);
    } else {
      for (final line in JobText.items(
        _bySentence(otherPreference),
        separators: ';\n',
      )) {
        final parts = JobText.items(line).map(_withoutPraise).toList();
        // "취업지원대상자, 장애인", but not "복지시설, 요양시설 등 근무자".
        final isList = parts.every(
          (part) => part.length <= 20 && RegExp(r'[자증험력인민]$').hasMatch(part),
        );
        preferred.addAll(isList ? parts : [_withoutPraise(line)]);
      }
    }

    // "수술팀: 임상경력 3년 이상 필수" can stand among the preferences.
    final needed = preferred.where((item) => item.endsWith('필수')).toList();
    preferred.removeWhere(needed.contains);
    required.addAll(needed.map(_named));

    final must = {...required}..remove('');
    final helps = {...preferred}..removeAll({...must, ''});
    if (helps.any((item) => RegExp(r'^경력 \d').hasMatch(item))) {
      helps.removeAll({'경력', '경력자'});
    }
    return JobRequirements(
      career: asksFor,
      education: schooling,
      required: [
        ...must.where((item) => !_formality.hasMatch(item)),
        ...must.where(_formality.hasMatch),
      ],
      preferred: helps.toList(),
      requiredText: requiredText,
      preferredText: preferredText,
      perksText: perksText,
    );
  }

  /// "호스피스전문간호사, …, 3년 이상 경력 간호사 중 최소 1가지 기준"
  static final _anyOf = RegExp(
    r'중\s*(?:최소\s*|어느\s*)?(?:하나|한\s*가지|1\s*(?:가지|개|항목)|택\s*1)',
  );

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
    final lines = _bySentence(text);
    final isForSome = JobText.items(
      lines,
      separators: ';\n',
    ).any(_forSome.hasMatch);
    return JobText.items(lines, separators: isForSome ? ';\n' : ',;\n');
  }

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

  /// What [certificate] asks for, and what it only prefers.
  static (List<String>, List<String>) _sort(String certificate) {
    final (ticked, typed) = JobText.other(certificate);
    final required = <String>[];
    final preferred = <String>[];
    final licences = <String>[];
    for (final item in _items('$ticked\n$typed')) {
      final plain = item
          .replaceAll(RegExp(r'\s*\(\s*(?:신입[^)]*가능|필수)\s*\)'), '')
          .trim();
      if (_licences.contains(plain)) {
        licences.add(plain);
      } else if (!_forSome.hasMatch(plain) &&
          RegExp(r'무관$|무관[(\s]|제한\s*없음|해당\s*없음|신입.*가능').hasMatch(plain)) {
        // "성별·나이 무관" asks for nothing.
        continue;
      } else if (plain.contains('우대')) {
        preferred.add(_withoutPraise(plain));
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

  static const _licences = {
    '간호사',
    '간호조무사',
    '요양보호사',
    '요양보호사1급',
    '사회복지사',
    '응급구조사',
    '물리치료사',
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
    '지원|수당|포상|휴가|상여|기숙사|통근|출퇴근|유류비|복지|감면|식사|제공|지급|경조',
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
    final match = RegExp(
      r'^(간호사|간호조무사)?\s*(?:국가\s*)?(면허|자격)?증?\s*'
      r'(?:소지자?|보유자?|취득자)?$',
    ).firstMatch(plain);
    if (match == null || match[1] == null && match[2] == null) return plain;
    return switch (match[1]) {
      '간호조무사' => '간호조무사 자격',
      '간호사' => '간호사 면허',
      _ => '${match[2]}증',
    };
  }

  /// "요양병원 근무자 우대" → "요양병원 근무자"
  static String _withoutPraise(String item) {
    final plain = item
        .replaceFirst(RegExp(r'^우대\s*(?:사항|조건)\s*:?\s*'), '')
        .replaceAll(RegExp(r'\s*\(\s*우대\s*\)'), '')
        .replaceFirst(
          RegExp(
            r'(?:은|는)?\s*(?:관[계련]\s*법령에\s*(?:의거(?:하여)?|따라)\s*)?'
            r'(?:채용\s*시\s*)?(?:특별\s*)?우대\s*(?:함|합니다)?(?=$|\()',
          ),
          '',
        )
        .replaceFirst(RegExp(r'.*해당\s*없음$'), '')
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
