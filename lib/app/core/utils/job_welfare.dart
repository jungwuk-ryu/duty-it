import 'package:duty_it/app/core/utils/job_text.dart';

/// What comes with the job besides pay.
class JobWelfare {
  const JobWelfare({
    this.perks = const [],
    this.insurance,
    this.retirement,
    this.accessibility = const [],
    this.text,
  });

  /// `기숙사`, `통근버스`, `직원 식당`
  final List<String> perks;

  /// `4대 보험`, or `고용보험·산재보험` when it is not all four.
  final String? insurance;

  /// `퇴직연금` or `퇴직금`
  final String? retirement;

  /// Facilities for people with disabilities.
  final List<String> accessibility;

  /// The employer's own words, where they are too long for [perks].
  final String? text;

  bool get isEmpty =>
      perks.isEmpty &&
      insurance == null &&
      retirement == null &&
      accessibility.isEmpty &&
      text == null;

  /// What people ask about first, in a sentence.
  String get headline {
    bool has(String word) => perks.any((perk) => perk.contains(word));
    final studies = has('교육비');
    if (has('기숙사') && has('통근버스')) return '기숙사와 통근버스가 있어요';
    if (has('기숙사')) return studies ? '기숙사가 있고 교육비도 지원해요' : '기숙사가 있어요';
    if (has('통근버스')) {
      return studies ? '통근버스가 있고 교육비도 지원해요' : '통근버스가 있어요';
    }
    if (studies) return '교육비를 지원해요';
    if (has('학자금')) return '자녀 학자금을 지원해요';
    if (perks.isNotEmpty || text != null) return '이런 복지가 있어요';
    return switch ((insurance, retirement)) {
      (final insurance?, final retirement?) => '$insurance과 $retirement이 있어요',
      (final only?, null) || (null, final only?) => '$only이 있어요',
      _ => '장애인 편의시설이 있어요',
    };
  }

  /// [alsoTyped] is benefits an employer put in another field.
  static JobWelfare parse({
    String insurance = '',
    String retirement = '',
    String others = '',
    String accessibility = '',
    String? alsoTyped,
  }) {
    final (ticked, typed) = JobText.other(others);
    final perks = {...JobText.items(ticked)};
    final own = [typed, ?alsoTyped].where((text) => text.isNotEmpty).join('\n');
    final ownItems = [
      for (final item in JobText.items(own, separators: ',;/\n'))
        if (!_isKnown(item, perks)) item,
    ];
    final isList = ownItems.every((item) => item.length <= 18);
    if (isList) perks.addAll(ownItems);

    final covers = [
      for (final (word, name) in const [
        ('국민연금', '국민연금'),
        ('의료보험', '건강보험'),
        ('고용보험', '고용보험'),
        ('산재보험', '산재보험'),
      ])
        if (insurance.contains(word)) name,
    ];
    final pension = JobText.clean(retirement);
    return JobWelfare(
      perks: perks.toList(),
      insurance: switch (covers.length) {
        0 => null,
        4 => '4대 보험',
        _ => covers.join('·'),
      },
      retirement: pension.isEmpty ? null : pension,
      accessibility: JobText.items(accessibility),
      text: isList ? null : JobText.block(own),
    );
  }

  /// Whether [item] only repeats a ticked box, a heading or what the law
  /// already gives everyone.
  static bool _isKnown(String item, Set<String> perks) =>
      RegExp(r'(?:4대|고용)\s*보험').hasMatch(item) ||
      RegExp(r'^\**\s*복지\s*사항\s*\**$').hasMatch(item) ||
      perks.contains(item.replaceFirst(RegExp(r'\s*(?:제공|운영|있음)$'), ''));
}
