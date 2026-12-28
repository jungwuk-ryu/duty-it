import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// Something written that was found on a picture, and where.
class FoundText {
  const FoundText(this.text, this.box, {this.isSure = true});

  final String text;
  final CaptureBox box;

  /// Whether it can hardly be anything else.
  final bool isSure;
}

/// The name beside a row of a table, and whether it may be another one.
typedef ReadName = ({String name, bool isSure});

/// Whose rows of a table are whose, by what was read beside them.
class TableNames {
  const TableNames._(this.names, this.column);

  /// One for each row. Null where there is none, as beside a row of sums.
  final List<ReadName?> names;

  /// From where to where the names are written. Null without any.
  final ({int left, int right})? column;

  static const none = TableNames._([], null);

  /// Finds the names of [rows] in [texts], on a picture that begins where they
  /// do. One that is [known] from before is no slip of the eye.
  factory TableNames.of(
    List<FoundText> texts,
    List<CaptureBox> rows, {
    Set<String> known = const {},
  }) {
    final words = [
      for (final row in rows)
        [
          for (final text in texts)
            if (text.box.centerY >= row.top && text.box.centerY < row.bottom)
              ..._wordsOf(text, known),
        ],
    ];
    final column = _columnOf(words);
    if (column == null) {
      return TableNames._([for (final _ in rows) null], null);
    }
    final (middle, reach) = column;
    final found = [
      for (final own in words)
        sortedBy([
          for (final word in own)
            if ((word.middle - middle).abs() < reach) word,
        ], (word) => (word.middle - middle).abs()).firstOrNull,
    ];
    return TableNames._(
      [
        for (final word in found)
          if (word == null) null else (name: word.text, isSure: word.isSure),
      ],
      (
        left: found.nonNulls.map((word) => word.left).reduce(math.min).floor(),
        right: found.nonNulls.map((word) => word.right).reduce(math.max).ceil(),
      ),
    );
  }

  /// Where most of the names are, and how far from there others may be. What
  /// somebody is, their number and their team stand in a column of their own
  /// as well, but there the same comes again and again, and names hardly do.
  static (double middle, double reach)? _columnOf(List<List<_Word>> words) {
    (double, double)? best;
    var most = 0.0;
    for (final row in words) {
      for (final word in row) {
        final reach = word.width * .75;
        final beside = [
          for (final row in words)
            for (final other in row)
              if ((other.middle - word.middle).abs() < reach) other,
        ];
        final score =
            {for (final other in beside) other.text}.length +
            {
                  for (final other in beside)
                    if (_surnames.contains(other.text[0])) other.text,
                }.length *
                .5 -
            // The middle one of them, and not one at the edge.
            medianOf([
                  for (final other in beside)
                    (other.middle - word.middle).abs(),
                ]) /
                reach;
        if (score > most) {
          most = score;
          best = (word.middle, reach);
        }
      }
    }
    return best;
  }

  /// What in [text] may be a name, each with about the place it has in it.
  static Iterable<_Word> _wordsOf(FoundText text, Set<String> known) sync* {
    final CaptureBox(:left, :width) = text.box;
    final each = width / math.max(1, text.text.length);
    for (final match in _parts.allMatches(text.text)) {
      final name = match.group(0)!.replaceAll(' ', '').toUpperCase();
      if (_others.contains(name)) continue;
      yield _Word(
        name,
        left + match.start * each,
        left + match.end * each,
        isSure: known.contains(name) || text.isSure && _isUsual(name),
      );
    }
  }

  /// `김하린`, `김하린A` or `김 하 린`.
  static final _parts = RegExp(
    '(?<![가-힣])(?:[가-힣]{2,4}|[가-힣](?: [가-힣]){1,3}|[가-힣] [가-힣]{2,3})'
    '(?:[A-Za-z1-9](?![A-Za-z0-9]))?(?![가-힣])',
  );

  /// Whether [name] is one of three syllables, as nearly all are, the first of
  /// them a surname. Else a part of it may be missing or misread.
  static bool _isUsual(String name) =>
      _surnames.contains(name[0]) &&
      name.replaceAll(RegExp('[^가-힣]'), '').length == 3;

  /// Whether one of the two names is easily taken for the other: they have as
  /// many syllables, and no more than two of the letters in them differ.
  static bool areAlike(String one, String other) {
    final own = _syllables(one);
    final its = _syllables(other);
    if (own.isEmpty || own.length != its.length) return false;
    var apart = 0;
    for (final (i, syllable) in own.indexed) {
      final mate = its[i];
      if (syllable ~/ 588 != mate ~/ 588) apart++;
      if (syllable % 588 ~/ 28 != mate % 588 ~/ 28) apart++;
      if (syllable % 28 != mate % 28) apart++;
    }
    return apart < 3;
  }

  /// Which of all syllables those in [name] are. Each has one of 21 vowels and
  /// 28 ends to every beginning.
  static List<int> _syllables(String name) => [
    for (final unit in name.codeUnits)
      if (unit >= 0xAC00 && unit <= 0xD7A3) unit - 0xAC00,
  ];

  /// What else stands beside the rows of a roster.
  static const _others = {
    '간호사', '수간호사', '책임', '책임간호사', '주임', '주임간호사', '선임', '일반', //
    '전담', '전담간호사', '신규', '조무사', '간호조무사', '보조', '보조원', '팀장', '파트장',
    '프리셉터', '프리셉티', '이름', '성명', '직급', '직위', '비고', '합계', '소계', '총계', '인원',
    '근무', '근무자', '근무표', '데이', '이브닝', '이브', '나이트', '오프', '휴무', '야간', '평일',
  };

  static final _surnames = {
    ...'김이박최정강조윤장임한오서신권황안송류유전홍고문양손배백허남심노하곽성차주우구민나진지엄채원천방공현함'
            '변염여추도소석선설마길연위표명기반라왕금옥육인맹제모탁국어은편용예경봉사부가복태목계피두감음빈동온'
            '호범좌간'
        .split(''),
  };
}

class _Word {
  const _Word(this.text, this.left, this.right, {required this.isSure});

  final String text;
  final double left;
  final double right;
  final bool isSure;

  double get middle => (left + right) / 2;
  double get width => right - left;
}
