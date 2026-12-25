import 'package:duty_it/app/core/utils/job_text.dart';

/// What a posting's pay is counted by.
enum JobPayPeriod {
  year('연봉'),
  month('월급'),
  day('일급'),
  hour('시급');

  const JobPayPeriod(this.label);

  final String label;
}

/// A posting's pay, read out of the employer's words.
class JobPay {
  const JobPay({
    required this.period,
    required this.from,
    this.to,
    this.isMinimum = false,
    this.bonus,
    this.isNegotiable = false,
    this.isBeforeTax = false,
    this.text,
  });

  final JobPayPeriod period;

  /// In won.
  final int from;

  /// The top of the range, or null when the posting gives one amount.
  final int? to;

  /// Whether [from] is only where the pay starts ("이상").
  final bool isMinimum;

  /// The bonus that comes on top of this, as Work24 counts it: `120%`.
  final String? bonus;

  /// It may change after the interview.
  final bool isNegotiable;

  /// The posting says it is before tax. Most say nothing.
  final bool isBeforeTax;

  /// The employer's own words, or null when the rest already says it all.
  final String? text;

  /// `280만원`, `280~320만원`, `약 235만원`, `3,700만원 이상`, `12,000원`
  String get amount => _amountOf(from, to);

  /// Whether [amount] leaves digits out, so [exact] is worth showing too.
  bool get isRounded => _isRounded(from) || to != null && _isRounded(to!);

  /// `2,356,880원`, for an amount that [amount] rounds.
  String? get exact {
    if (!isRounded) return null;
    final to = this.to;
    return to == null
        ? '${_commas(from)}원'
        : '${_commas(from)}~${_commas(to)}원';
  }

  /// The same pay by the year or the month: `1년이면 3,360만원`,
  /// `한 달이면 약 308만원`. Plain arithmetic, and nothing for hourly or daily
  /// pay, which depends on hours the posting may not give.
  String? get converted {
    final to = this.to;
    switch (period) {
      case JobPayPeriod.month:
        final top = to == null ? null : to * 12;
        return '1년이면 ${_amountOf(from * 12, top)}';
      case JobPayPeriod.year:
        final top = to == null ? null : to ~/ 12;
        return '한 달이면 ${_amountOf(from ~/ 12, top)}';
      case JobPayPeriod.day || JobPayPeriod.hour:
        return null;
    }
  }

  String _amountOf(int from, int? to) {
    final about = _isRounded(from) || to != null && _isRounded(to) ? '약 ' : '';
    final (start, startUnit) = _split(from);
    if (to == null) return '$about$start$startUnit${isMinimum ? ' 이상' : ''}';

    final (end, unit) = _split(to);
    if (startUnit == unit) return '$about$start~$end$unit';
    // "9~12만원" rather than "90,000원~12만원".
    return from % _man == 0 && unit == '만원'
        ? '$about${from ~/ _man}~$end$unit'
        : '$about$start$startUnit~$end$unit';
  }

  /// Reads [raw], or gives null when it names no amount, or several, or one
  /// that cannot be for its period.
  static JobPay? parse(String raw) {
    final text = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp('[∼〜～]'), '~')
        .trim()
        .replaceFirst(RegExp(r'[\s,]+$'), '');
    final leading = text.replaceFirstMapped(
      _perPeriod,
      (match) => '${match[2] == '년' ? '연' : match[2]} ${match[1]}',
    );
    final match = _leading.firstMatch(leading);
    if (match == null) return null;

    final word = match.namedGroup('period');
    final period = switch (word?[0]) {
      '월' => JobPayPeriod.month,
      '일' => JobPayPeriod.day,
      '시' => JobPayPeriod.hour,
      _ => JobPayPeriod.year,
    };
    final from = _parse(match.namedGroup('from')!, match.namedGroup('unit')!);
    // "4,700만원~" can only be a year's pay; a smaller one could be anything.
    if (word == null && from < 2000 * _man) return null;
    var rest = leading.substring(match.end);

    int? to;
    final range = _upTo.firstMatch(rest);
    if (range != null) {
      to = _parse(range.namedGroup('to')!, range.namedGroup('unit')!);
      rest = rest.substring(range.end);
    }
    if (!_isPlausible(from, period) ||
        to != null && (!_isPlausible(to, period) || to < from)) {
      return null;
    }
    // "연봉 3,700만원, 4년차 4,200만원" is more than one amount can say.
    final others = rest.replaceAll(RegExp(r'상여금[^,)]*'), '');
    if (_anAmount.hasMatch(others)) return null;

    final leftover = rest
        .replaceAll(_bonus, '')
        .replaceAll(_negotiable, '')
        .replaceAll(_beforeTax, '')
        .replaceAll(RegExp(r'이상|이하|부터'), '')
        .replaceAll(RegExp(r'[\s,()~.]'), '');
    return JobPay(
      period: period,
      from: from,
      to: to == from ? null : to,
      isMinimum: to == null && _andUp.hasMatch(rest),
      bonus: switch (_bonus.firstMatch(rest)?[1]) {
        final figure? => '$figure%',
        null => null,
      },
      isNegotiable: _negotiable.hasMatch(rest),
      isBeforeTax: _beforeTax.hasMatch(text),
      text: leftover.isEmpty ? null : text,
    );
  }

  /// What [duties] say it pays, where that is not [registered]: "급여 : 월
  /// 280만원 이상" under a pay of 290만원.
  static String? otherwise(JobPay? registered, String duties) {
    final text = duties.replaceAll('\r', '\n').replaceAll(RegExp('[∼〜～]'), '~');
    for (final match in _inWords.allMatches(text)) {
      final won = _parse(
        match.namedGroup('from')!,
        match.namedGroup('unit') ?? match.namedGroup('last')!,
      );
      final label = match[0]!;
      final period = switch (won) {
        _ when label.contains(RegExp('시급|시간당')) => JobPayPeriod.hour,
        _ when label.contains('일급') => JobPayPeriod.day,
        >= 1200 * _man => JobPayPeriod.year,
        >= 80 * _man => JobPayPeriod.month,
        _ => null,
      };
      if (period == null || !_isPlausible(won, period)) continue;
      if (registered != null && registered._covers(won, period)) continue;
      return JobText.quote(text, match);
    }
    return null;
  }

  /// "급여: 월 300만원 이상", "월급 세후 230 - 270만원", "D/E 간호사 : 260만원",
  /// but not "수습기간 급여 …" or what nursing assistants get.
  static final _inWords = RegExp(
    r'(?<!수습[^\n]{0,12}|퇴직\s?|상여[^\n]{0,6}|최저\s?|별도로\s?)'
    r'(?:(?:급여|월급|연봉|시급|일급|임금|보수|기본급|시간당)(?![가-힣]*(?:수당|상여|인상))'
    r'(?:\s*(?:조건|수준|안내))?|(?<![가-힣])[A-Z/·\s]{0,6}(?:[가-힣]+\s?)?간호사\s*(?=:))'
    r'[^\d\n수상장포별]{0,14}'
    '(?<from>$_number)\\s*'
    '(?:(?<unit>$_unit)|[~-]\\s*(?:$_number)\\s*(?<last>$_unit))',
  );

  /// Whether the pay takes in [won] a [period], give or take what rounding and
  /// a month's twelfth of a year leave.
  bool _covers(int won, JobPayPeriod period) {
    int? monthly(int? amount, JobPayPeriod by) => switch (by) {
      _ when amount == null => null,
      JobPayPeriod.year => amount ~/ 12,
      _ => amount,
    };
    final isByMonth = {JobPayPeriod.year, JobPayPeriod.month};
    if (period != this.period &&
        !(isByMonth.contains(period) && isByMonth.contains(this.period))) {
      return false;
    }
    final said = monthly(won, period)!;
    final low = monthly(from, this.period)!;
    final high = monthly(to, this.period) ?? low;
    return said >= low * .98 && said <= high * 1.02;
  }

  /// Whether [text] names what the job pays, if in no way to sum up. "나이트
  /// 수당 1개당 9만원" does not.
  static bool isNamedIn(String text) =>
      RegExp(r'\d{2},?\d{3},?\d{3}').hasMatch(text) ||
      _anAmount
          .allMatches(text)
          .any(
            (match) =>
                !RegExp(r'수당[^,.;/\n]*$')
                    .hasMatch(text.substring(0, match.start)),
          );

  static const _man = 10000;

  static const _number = r'\d{1,3}(?:,\d{3})+|\d+(?:\.\d+)?';
  static const _unit = r'천\s?만\s?원?|천(?!\s?\d)|만\s?원?|원';

  /// "월급 2,800,000원", "세전 연 4,606만원", "4,700만원"
  static final _leading = RegExp(
    r'^(?:\(?세전\)?\s*)?'
    r'(?:(?<period>연봉|연|월급여?|월|일급|일|시급|시)\s*(?::\s*)?)?'
    r'(?:\(?세전\)?\s*)?(?:약\s*)?'
    '(?<from>$_number)\\s*(?<unit>$_unit)',
  );

  /// "230만원/월"
  static final _perPeriod = RegExp(
    '^((?:$_number)\\s*(?:$_unit))\\s*/\\s*(월|연|년|일|시)',
  );
  static final _upTo = RegExp(
    r'^\s*(?:이상)?\s*[~-]\s*(?:약\s*)?'
    '(?<to>$_number)\\s*(?<unit>$_unit)\\s*(?:이하)?',
  );
  static final _andUp = RegExp(r'^\s*(?:이상|부터|~|\+)');
  static final _anAmount = RegExp('(?:$_number)\\s*(?:천?\\s?만\\s?원|만|원|천)');
  static final _bonus = RegExp(r'상여금\s*:\s*([\d,.]+)\s*\(미\s*포함\)');
  static final _negotiable = RegExp(
    r'\(?\s*면접\s*후\s*(?:재?조정|협의)\s*(?:가능)?\s*\)?',
  );
  static final _beforeTax = RegExp(r'세전|공제\s?전');

  static int _parse(String digits, String unit) {
    final scale = switch (unit.replaceAll(' ', '')) {
      '원' => 1,
      '천' || '천만' || '천만원' => 1000 * _man,
      _ => _man,
    };
    return (double.parse(digits.replaceAll(',', '')) * scale).round();
  }

  static bool _isPlausible(int won, JobPayPeriod period) => switch (period) {
    JobPayPeriod.year => won >= 1000 * _man && won <= 30000 * _man,
    JobPayPeriod.month => won >= 30 * _man && won <= 3000 * _man,
    JobPayPeriod.day => won >= 3 * _man && won <= 200 * _man,
    JobPayPeriod.hour => won >= 5000 && won <= 30 * _man,
  };

  static bool _isRounded(int won) => won >= 10 * _man && won % _man != 0;

  /// `280` and `만원`, `12,000` and `원`, `1억 2,000` and `만원`
  static (String, String) _split(int won) {
    if (won < 10 * _man) return (_commas(won), '원');
    final man = won ~/ _man;
    if (man < _man) return (_commas(man), '만원');
    final rest = man % _man;
    return rest == 0
        ? ('${man ~/ _man}', '억원')
        : ('${man ~/ _man}억 ${_commas(rest)}', '만원');
  }

  static String _commas(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}
