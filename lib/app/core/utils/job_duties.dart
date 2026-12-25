import 'package:duty_it/app/core/utils/job_text.dart';

enum JobLineKind { heading, item, plain }

/// A line of what the employer typed about the job, by how it was marked.
class JobLine {
  const JobLine(this.kind, this.text, {this.label, this.number});

  final JobLineKind kind;

  /// What stands before the colon: `근무형태` of `1. 근무형태 : 3교대`.
  final String? label;
  final String text;

  /// The number of an item in a numbered list.
  final String? number;

  @override
  bool operator ==(Object other) =>
      other is JobLine &&
      other.kind == kind &&
      other.label == label &&
      other.text == text &&
      other.number == number;

  @override
  int get hashCode => Object.hash(kind, label, text, number);

  @override
  String toString() => '${kind.name}(${[?number, ?label, text].join(' | ')})';
}

/// What the job is, and where in the hospital.
class JobDuties {
  const JobDuties({this.department, this.lines = const []});

  /// `소화기내과`, `분만실, NICU`, `병동`
  final String? department;
  final List<JobLine> lines;

  /// Reads [raw]. The postings gathered from hospitals' own pages start with
  /// the department ([startsWithDepartment]): `근무지: 분만실, NICU`. Others
  /// name it in the [title]: `병동 간호사 모집`.
  static JobDuties? parse(
    String raw, {
    String title = '',
    bool startsWithDepartment = false,
  }) {
    var text = JobText.block(raw) ?? '';
    String? department;
    if (startsWithDepartment) {
      text = text.replaceFirstMapped(RegExp(r'^근무지\s*:\s*(.*)\n?'), (match) {
        final (named, isWhole) = _workplace(match[1]!);
        department = named;
        return isWhole ? '' : match[0]!;
      });
    }
    if (department == null) {
      final named = {for (final match in _units.allMatches(title)) match[0]!};
      // "병동 간호사(간호간병통합병동)" names one ward twice.
      named.removeWhere(
        (unit) => named.any((other) => other != unit && other.endsWith(unit)),
      );
      if (named.isNotEmpty && named.length <= 3) department = named.join('·');
    }
    final lines = [
      for (final line in text.split('\n'))
        if (line.isNotEmpty) ?_line(line),
    ];
    if (department == null && lines.isEmpty) return null;
    return JobDuties(department: department, lines: lines);
  }

  /// The department in [raw], what a hospital put as the place of work, and
  /// whether there is nothing more to it. Where the hospital is has a section
  /// of its own.
  static (String?, bool) _workplace(String raw) {
    final parts = [
      for (final part in JobText.items(raw.replaceAll(_addressInBrackets, '')))
        if (!_address.hasMatch(part) && !part.endsWith('병원')) part,
    ];
    final all = parts.join(', ');
    // Few enough to read at a glance: "외래(주사실, …), 특수부서(…), 병동(…)"
    // can do without the brackets.
    final short = all.length > 40 ? all.replaceAll(_brackets, '') : all;
    // "인력 운영에 따라 다른 부서에서도 근무 가능" is no department.
    final isPlace =
        short.isNotEmpty &&
        short.length <= 40 &&
        !short.contains(':') &&
        !RegExp('가능|따라|예정|협의').hasMatch(short.replaceAll(_brackets, ''));
    return isPlace ? (short, short == all) : (null, false);
  }

  static final _brackets = RegExp(r'\s*\([^)]*\)');

  /// "인천광역시 서해구 심곡로 100번길 25", "부산시 해운대구"
  static final _address = RegExp(
    r'[로길]\s?\d|^(?:[가-힣]+[시도]\s)?[가-힣]+(?:[구군]|(?<!병)동)(?:\s|$)',
  );
  static final _addressInBrackets = RegExp(r'\s*\([^)]*[로길]\s?\d[^)]*\)');

  /// Where in a hospital nurses work, as titles name it: `내과계병동`, but not
  /// the ward of `3교대병동` or `병동도우미`.
  static final _units = RegExp(
    '간호·?간병\\s통합\\s?병동|[가-힣·]+(?<!교대|전담|간호사|병원|[·및])병동(?!도우미)|'
    '(?:일반|통합|호스피스|정신건강의학과)\\s병동|병동(?!도우미)|산후조리원|'
    '신생아\\s?중환자실|중환자실|응급실|응급의료센터|수술실|분만실|신생아실|회복실|'
    '주사실|내시경실|내시경센터|인공신장실|인공신장센터|투석실|검진센터|외래',
  );

  static JobLine? _line(String line) {
    final titled = _titled.firstMatch(line);
    if (titled != null) {
      final title = [for (var i = 1; i <= titled.groupCount; i++) ?titled[i]]
          .first
          .trim();
      return title.isEmpty ? null : JobLine(JobLineKind.heading, title);
    }

    final number = _numbered.firstMatch(line);
    final mark = _marked.firstMatch(line);
    final bullet = _bulleted.firstMatch(line);
    final rest = (number?[2] ?? mark?[1] ?? bullet?[1] ?? line).trim();
    // A row of dashes or stars.
    if (!RegExp(r'[가-힣a-zA-Z0-9]').hasMatch(rest)) return null;

    final (label, text) = _split(rest);
    if (bullet != null) return JobLine(JobLineKind.item, text, label: label);
    if (label != null) return JobLine(JobLineKind.plain, text, label: label);
    if (number == null && mark == null) return JobLine(JobLineKind.plain, text);

    // "■ 근무 조건", but not "■ 성실히 근무할 분을 찾습니다".
    final isTitle =
        text.length <= 20 && !RegExp(r'[.!~,]$|[다요]$').hasMatch(text);
    return isTitle
        ? JobLine(
            JobLineKind.heading,
            text.replaceFirst(RegExp(r'\s*[::]$'), ''),
          )
        : JobLine(JobLineKind.item, text, number: number?[1]);
  }

  /// Splits `근무시간 : 09:00~18:00` at its first colon.
  static (String? label, String text) _split(String line) {
    final match = RegExp(r'^([가-힣][가-힣\s·/()]{0,12}?)\s*[::]\s*(\S.*)$')
        .firstMatch(line);
    return match == null ? (null, line) : (match[1]!.trim(), match[2]!);
  }

  static final _titled = RegExp(
    r'^[■□▣◆◇◈●★☆▶▷◎*-]*\s*'
    r'(?:\[([^\[\]]{1,24})\]|<([^<>]{1,24})>|【([^【】]{1,24})】|'
    r'〈([^〈〉]{1,24})〉|《([^《》]{1,24})》|\(([가-힣][가-힣\s]{1,9})\))'
    r'\s*:?\s*$',
  );
  static final _numbered = RegExp(
    '^\\(?(\\d{1,2})\\s*(?:\\)|\\.(?!${JobText.dayOfMonth}))'
    r'(?!\d)\s*(\S.*)$',
  );
  static final _marked = RegExp(
    r'^[■□▣◆◇◈●★☆▶▷▪▸◎⊙◉ㅁ※✅📌📢]+\s*(.*?)\s*[■□▣◆◇◈●★☆◀◁]*$',
    unicode: true,
  );
  static final _bulleted = RegExp(
    r'^(?:[-–—•·∙ㆍ‧・*＊○◦ㅇ❍>→➤☞☐✔✓]+\s*|[Oo]\s+)(.*)$',
  );
}
