import 'package:duty_it/app/core/utils/job_text.dart';

/// How a job is held: `정규직`, or `계약직` for 12 months.
class JobContract {
  const JobContract(
    this.label, {
    this.notes = const [],
    this.months,
    this.otherwise,
  });

  final String label;

  /// `12개월`, `정규직 전환 검토`, `시간제`, `대체인력`
  final List<String> notes;

  /// How long it runs, where it has an end.
  final int? months;

  /// The posting's own words, where they say it is held otherwise.
  final String? otherwise;

  /// Whether it is over before a year is, with no word of going on.
  bool get endsWithinYear =>
      (months ?? 12) < 12 && !notes.any((note) => note.contains('전환'));

  /// Reads [raw], the posting's kind of contract. Where that is left out or
  /// covers several jobs, [title] may tell the nurses' own: "계약직 약사,
  /// 정규직 간호사". [duties] can say something else than was registered.
  static JobContract? parse(
    String raw, {
    String title = '',
    String duties = '',
  }) {
    final registered = _registered(JobText.clean(raw), title);
    if (registered == null) return null;
    final JobContract(:label, :notes, :months) = registered;
    return JobContract(
      label,
      notes: notes,
      months: months,
      otherwise: _otherwise(registered, duties.replaceAll('\r', '\n')),
    );
  }

  static JobContract? _registered(String text, String title) {
    if (!text.contains('기간의 정함이')) {
      final kinds = JobText.items(text, separators: ',;/').toSet();
      final isOpen =
          kinds.isEmpty ||
          kinds.contains('기타') ||
          kinds.length > 1 && kinds.contains('정규직');
      final titled = isOpen ? _kindsForNurses(title) : const <String>{};
      final label = (titled.isEmpty ? kinds : titled).join('·');
      if (label.isEmpty) return null;

      final months = int.tryParse(
        RegExp('$_kind\\s*\\(?\\s*(\\d{1,2})\\s*개월').firstMatch(title)?[1] ??
            '',
      );
      return JobContract(
        label,
        months: months,
        notes: [
          if (months != null) '$months개월',
          if (!label.contains('정규직') && _turnsRegular.hasMatch(title)) '정규직 전환',
        ],
      );
    }
    // Work24: "기간의 정함이 있는 근로계약12 개월/ 계약기간 만료 후
    // 상용직전환검토/ 파견근로 비희망/ 대체인력채용 희망"
    final months = int.tryParse(
      RegExp(r'(\d+)\s*개월').firstMatch(text)?[1] ?? '',
    );
    final isOpenEnded = text.contains('정함이 없는');
    final isPartTime = text.contains('시간(선택)제');
    return JobContract(
      !isOpenEnded
          ? '계약직'
          : isPartTime
          ? '시간제'
          : '정규직',
      months: months,
      notes: [
        if (months != null) '$months개월',
        if (text.contains('상용직전환검토')) '정규직 전환 검토',
        if (isPartTime) isOpenEnded ? '기간 제한 없음' : '시간제',
        if (RegExp(r'대체인력채용\s*희망').hasMatch(text)) '대체인력',
        if (RegExp(r'파견근로\s*희망').hasMatch(text)) '파견 근무',
      ],
    );
  }

  static const _kind =
      r'(?:비?정규직(?!\s*(?:으로\s*)?전환)|무기계약직?|공무직|공무원|계약직|기간제|임시직|촉탁직)';

  /// "정규직 및 비정규직 간호사", "계약직(사무보조원, 간호사, …)", but not
  /// "정규직 기술원, 신규간호사"
  static final _forNurses = RegExp(
    '($_kind(?:\\s*(?:및|또는|[·/,&])\\s*$_kind)*)'
    r'(?:\s*\([^()]*\))?'
    '(?:\\s*\\([^()]*|(?:(?!$_kind)[^,()/])*)간호사'
    '|간호사\\s*\\(\\s*($_kind)',
  );

  static Set<String> _kindsForNurses(String title) {
    Set<String> kindsIn(String text) => {
      for (final match in RegExp(_kind).allMatches(text)) match[0]!,
    };
    final named = {
      for (final match in _forNurses.allMatches(title))
        ...kindsIn(match[1] ?? match[2]!),
    };
    if (named.isNotEmpty) return named;
    final all = kindsIn(title);
    return all.length == 1 ? all : const {};
  }

  static final _turnsRegular = RegExp(r'(?:정규직|상용직)\s*(?:으로\s*)?(?:의\s*)?전환');

  /// "고용형태 : 정규직", "[고용형태]", "채용형태"
  static final _heading = RegExp(r'(?:고용|채용|근로|근무|계약)\s*형태');

  static String? _otherwise(JobContract registered, String duties) {
    final isRegular = registered.label == '정규직';
    if (!isRegular && registered.label != '계약직') return null;
    var isHeaded = false;
    for (final match in RegExp(r'[^\n]+').allMatches(duties)) {
      final line = match[0]!;
      final kinds = [
        for (final kind in RegExp(_kind).allMatches(line)) kind[0]!,
      ];
      final isAbout =
          isHeaded ||
          _heading.hasMatch(line) ||
          RegExp('^\\W*$_kind').hasMatch(line);
      isHeaded = _heading.hasMatch(line) && kinds.isEmpty;
      final months = RegExp('$_kind\\s*\\(?\\s*(\\d{1,2})\\s*개월')
          .firstMatch(line)?[1];
      final differs =
          isAbout &&
              (kinds.any((kind) => (kind == '정규직') != isRegular) ||
                  months != null &&
                      registered.months != null &&
                      int.parse(months) != registered.months) ||
          isRegular && _turnsRegular.hasMatch(line);
      if (differs) return JobText.quote(duties, match);
    }
    return null;
  }
}
