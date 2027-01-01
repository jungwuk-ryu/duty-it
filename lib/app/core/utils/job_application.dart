import 'package:duty_it/app/core/utils/job_text.dart';

/// How to apply, and what happens after.
class JobApplication {
  const JobApplication({
    this.channels = const [],
    this.how,
    this.steps = const [],
    this.stepsText,
    this.documents = const [],
    this.documentsText,
  });

  /// `고용24`, `채용 홈페이지`, `이메일`, `팩스`, `우편`, `방문`
  final List<String> channels;

  /// What the employer adds on how to apply.
  final String? how;

  /// `서류`, `면접`, `신체검사`
  final List<String> steps;

  /// What the employer adds on the steps, or all of it where it is no list.
  final String? stepsText;

  final List<String> documents;
  final String? documentsText;

  bool get isEmpty =>
      channels.isEmpty &&
      how == null &&
      steps.isEmpty &&
      stepsText == null &&
      documents.isEmpty &&
      documentsText == null;

  bool get takesWork24 => channels.contains(_work24);
  bool get takesFax => channels.contains('팩스');

  String get headline {
    if (isEmpty) return '지원 방법은 원문에서 확인해 보세요';
    if (takesWork24) return '고용24에서 바로 지원할 수 있어요';
    if (channels.isEmpty) return '이렇게 지원해요';
    if (channels.first == _homepage) return '채용 홈페이지에서 지원해요';
    final only = channels.length == 1;
    if (only && channels.first == '방문') return '직접 방문해서 지원해요';
    final by = switch (channels.last) {
      '방문' || '우편' => '으로',
      _ => '로',
    };
    return '${channels.join('·')}$by 지원해요';
  }

  static JobApplication parse({
    String receipt = '',
    String selection = '',
    String documents = '',
  }) {
    final (channels, how) = _receipt(receipt);
    final (steps, stepsText) = _selection(selection);
    final (papers, papersText) = _documents(documents);
    return JobApplication(
      channels: channels,
      how: how,
      steps: steps,
      stepsText: stepsText,
      documents: papers,
      documentsText: papersText,
    );
  }

  static const _work24 = '고용24';
  static const _homepage = '채용 홈페이지';

  /// From the least trouble to the most.
  static final _channels = {
    _work24: RegExp(r'^고용24$'),
    _homepage: RegExp(
      r'홈페이지|채용\s?사이트|온라인|인터넷|채용정보|채용시스템|바로가기|recruit|link',
      caseSensitive: false,
    ),
    '이메일': RegExp('메일|e-?mail|전자우편|@', caseSensitive: false),
    '팩스': RegExp(r'팩\s?스|fax', caseSensitive: false),
    '우편': RegExp('(?<!전자)우편'),
    '방문': RegExp('방문'),
  };

  static final _formAtHomepage = RegExp(r'홈페이지[^.;\n]*?(?:다운|내려\s?받|양식|서식|첨부)');

  static (List<String>, String?) _receipt(String raw) {
    final (ticked, typed) = JobText.other(raw);
    final found = <String>{};
    final words = <String>[];
    void look(String text) {
      // "온라인 지원만 가능(이메일 및 우편접수 불가)"
      final offered = text.replaceAll(RegExp(r'[^,;\n()]*불가'), '');
      // An address is no way to apply by itself: jobs@recruit.com is a mail.
      final plain = offered.replaceAll(RegExp(r'(?<!\S)\S+@\S+'), '@');
      Iterable<String> named(String text) => [
        for (final MapEntry(key: name, value: pattern) in _channels.entries)
          if (pattern.hasMatch(text)) name,
      ];
      // "홈페이지에서 지원서 양식을 내려받아 이메일 접수" goes by mail.
      final sent = named(plain.replaceAll(_formAtHomepage, ''));
      found.addAll(sent.isEmpty ? named(plain) : sent);
    }

    for (final item in JobText.items(ticked)) {
      if (_channels.containsKey(item)) {
        found.add(item);
      } else {
        words.add(item);
        look(item);
      }
    }
    final own = JobText.block(typed);
    if (own != null) {
      words.add(own);
      if (found.isEmpty) {
        look(own);
      } else if (RegExp(r'@|(?<!고용24 )이메일\s*(?:접수|제출)').hasMatch(own)) {
        // A box nobody ticked: "방문,기타(이메일(…) 접수)".
        found.add('이메일');
      }
    }
    // "본원 채용 홈페이지 온라인 접수" tells nothing the channel has not.
    final how = words.where(
      (text) =>
          text.contains('\n') ||
          text.length > 40 ||
          RegExp(r'[\d@:(]|만\s').hasMatch(text) ||
          !found.contains(_homepage),
    );
    final said = how.where(
      (text) => !RegExp(
        r'^(?:방문|우편|이메일|e-?mail|팩스|fax|및|또는|접수|[\s·,/])+$',
        caseSensitive: false,
      ).hasMatch(text),
    );
    return (
      [
        for (final name in _channels.keys)
          if (found.contains(name)) name,
      ],
      said.isEmpty ? null : said.join('\n'),
    );
  }

  static (List<String>, String?) _selection(String raw) {
    final (ticked, typed) = JobText.other(raw);
    final own = JobText.block(typed);
    final text = JobText.block(ticked);
    if (text == null) return (const [], own);
    if (text.contains('\n')) return (const [], JobText.block(raw));

    // "서류 → 면접 → 최종합격. 면접 2027년 1월 중"
    final [flow, ...dates] = _parted(text)
        .split(RegExp(r'(?<=[가-힣)])\.\s+(?=\S)'));
    final items = JobText.items(flow.replaceAll(_next, ','));
    final hasExamStep = items.any(
      RegExp(r'^(?:\d\s*차\s*)?(?:채용\s*)?신체검사').hasMatch,
    );
    var hasDetails = dates.isNotEmpty;
    final names = <String>[];
    for (final item in items) {
      final plain = item.replaceAll(RegExp('\\s*$_bracket'), '').trim();
      // "서류전형은 채용 시까지, 합격자 개별 발표" tells of steps and is none.
      if (RegExp(r'[은는]\s|^합격자\s*개별').hasMatch(plain)) {
        hasDetails = true;
        continue;
      }
      final note = RegExp(r'\(([^)]*)\)').firstMatch(item)?[1] ?? '';
      if (note.isNotEmpty && !note.contains(RegExp('합격자|신체검사'))) {
        hasDetails = true;
      }
      // "면접전형(면접 후 신체검사 실시)" is two steps, and so is "최종합격
      // (신체검사)", the other way around.
      final hasExam = !hasExamStep && note.contains('신체검사');
      final isLast = plain.contains('합격');
      if (hasExam && isLast) names.add('신체검사');
      names.add(plain.isEmpty ? item : plain);
      if (hasExam && !isLast) names.add('신체검사');
    }
    if (names.any(_isUnclear.hasMatch)) return (const [], JobText.block(raw));
    final short = [for (final name in names) _step(name)];
    final steps = [
      for (final (index, step) in short.indexed)
        // "1차 면접, 2차 면접" are two steps, and so need their numbers.
        short.where((other) => other == step).length > 1
            ? _step(names[index], numbered: true)
            : step,
    ];
    if (steps.length > 7 || steps.any((step) => step.length > 13)) {
      return (const [], JobText.block(raw));
    }
    return (steps, own ?? (hasDetails ? text : null));
  }

  /// "(5배수)", with room for brackets of its own.
  static const _bracket = r'\((?:[^()]|\([^()]*\))*\)';

  static const _stage =
      r'(?:\d\s*차\s*)?[가-힣]*(?:전형|심사|면접|시험|평가|검사|검진|합격)(?![가-힣])';

  /// What leads from one step to the next: an arrow, a dash, or "후", if there
  /// is anything.
  static final _next = RegExp(
    r'\s*(?:→|->|>|➜|▶|\s[-–]\s|(?<=[가-힣)])-(?=[가-힣])|'
    '(?<=서류|전형|심사|면접|시험|평가|검사|검진|합격)\\s*후\\s*(?=,|$_stage)|'
    '(?<=전형)\\s+(?=(?!합격)$_stage))\\s*',
  );

  /// A name that holds another step's number, or who may take the next one.
  static final _isUnclear = RegExp(
    r'\s(?:\(?\d[.)]|\d\s*(?:차|단계))\s*[가-힣]|한하여|한해|대상$',
  );

  /// [text] with a comma before every step that its number tells from the one
  /// before, as in "1.서류전형 2.면접전형" or "1차(서류) 2차(면접)".
  static String _parted(String text) {
    var parted = text
        .replaceAllMapped(
          RegExp('[①-⑨]'),
          (match) => ' ${match[0]!.codeUnitAt(0) - 0x245F}. ',
        )
        // "1,2차 면접" is said in one.
        .replaceAllMapped(
          RegExp(r'(?<![\d./])(\d)\s*차?\s*[,·ㆍ&]\s*(?=\d\s*차)'),
          (match) => '${match[1]}·',
        )
        // "1차 - 서류전형"
        .replaceAllMapped(
          RegExp(r'(\d\s*(?:차|단계))\s*[-–:.]\s*(?=[가-힣])'),
          (match) => '${match[1]} ',
        )
        // "1차(서류전형)"
        .replaceAllMapped(
          RegExp('(\\d\\s*(?:차|단계))\\s*(?=\\([가-힣])($_bracket)'),
          (match) =>
              '${match[1]} ${match[2]!.substring(1, match[2]!.length - 1)}',
        );
    for (final number in [
      RegExp(r'(?<![^\s,+/&·ㆍ])\(?(\d)[.)](?=\s*[가-힣])'),
      RegExp(r'(?<![\d가-힣]|\d·)(\d)\s*(?:차|단계)(?=\s*[가-힣])'),
    ]) {
      final found = [for (final match in number.allMatches(parted)) match[1]];
      if (found.length > 1 && '123456789'.startsWith(found.join())) {
        parted = parted
            .replaceAllMapped(number, (match) => ',${match[0]}')
            .replaceAll(RegExp(r'\s*(?:[+/&·ㆍ]|및|(?<=[\s)])후)\s*(?=,)'), '');
      }
    }
    return parted;
  }

  /// "1차 서류전형" → "서류"
  static String _step(String name, {bool numbered = false}) {
    final step = numbered
        ? name
        : name.replaceFirst(RegExp(r'^\d\s*(?:차|단계)\s*[:)]?\s*(?=\S)'), '');
    if (RegExp(r'^최종\s*합격').hasMatch(step)) {
      // "최종합격자 채용신체검사"
      return step.contains('신체검사') ? '신체검사' : '최종 합격';
    }
    return step
        .replaceAll(RegExp(r'(?<=\S)\s*(?:전형|심사|시험)(?=\s|$|·)'), '')
        .replaceAll(RegExp(r'\s*(?:및|/)\s*'), '·')
        .trim();
  }

  static (List<String>, String?) _documents(String raw) {
    final (ticked, typed) = JobText.other(raw);
    final papers = <String>{
      for (final item in JobText.items(ticked))
        item == '자사이력서양식' ? '지정 이력서 양식' : item,
    };
    var text = JobText.block(typed);
    if (text != null && _isPaperList(JobText.items(typed))) {
      papers.addAll(JobText.items(typed));
      text = null;
    }
    // "증빙서류는 최종 합격 후 제출" is a sentence, not a paper.
    if (!_isPaperList(papers)) return (const [], JobText.block(raw));
    return (papers.toList(), text);
  }

  static bool _isPaperList(Iterable<String> items) =>
      items.length <= 12 &&
      items.every(
        (item) =>
            item.length <= 60 &&
            !RegExp(
              r'참조|참고|한하여|한해|경우만|문의|바랍|주세요|요청|https?:|www\.|@|\d{2,4}-\d{3,4}|제출(?:$|서류$)',
            ).hasMatch(item),
      );
}
