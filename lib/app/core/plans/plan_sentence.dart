import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// What somebody writes down of an appointment, such as ‘24일 저녁 7시 디너’:
/// its days, its time, and what is left of it, the name.
///
/// All of it is read by rules on the phone. What they do not understand stays
/// in the name, where one sees it.
@immutable
class PlanSentence {
  const PlanSentence({
    required this.title,
    this.day,
    this.nights,
    this.start,
    this.end,
    this.isAllDay = false,
    this.isEitherHalf = false,
    this.repeats = false,
  });

  /// Reads [text] as it is meant on [today]. A number without a month is a day
  /// of [month] where one is looking at another than this.
  factory PlanSentence.read(
    String text, {
    required DateTime today,
    DateTime? month,
  }) => _Reader(text, AppUtils.calendarDay(today), month ?? today).read();

  final String title;

  /// The day it is on, or the first of several. Null where none is named.
  final DateTime? day;

  /// How many nights it goes on for. Null where nothing is said of it.
  final int? nights;

  /// Minutes after the midnight [day] begins with. ‘24일 밤 12시’ is 24 hours
  /// into that day, and with that on the next.
  final int? start;

  /// Minutes after the same midnight, or after the one the last day begins
  /// with where it goes on for [nights].
  final int? end;

  /// It says that it takes the whole day.
  final bool isAllDay;

  /// ‘8시’ alone may be in the morning as well as in the evening: [start] is
  /// the likelier of the two.
  final bool isEitherHalf;

  /// ‘매주 수요일’ is on more days than the one that was read.
  final bool repeats;

  @override
  bool operator ==(Object other) =>
      other is PlanSentence &&
      other.title == title &&
      other.day == day &&
      other.nights == nights &&
      other.start == start &&
      other.end == end &&
      other.isAllDay == isAllDay &&
      other.isEitherHalf == isEitherHalf &&
      other.repeats == repeats;

  @override
  int get hashCode => Object.hash(
    title,
    day,
    nights,
    start,
    end,
    isAllDay,
    isEitherHalf,
    repeats,
  );

  @override
  String toString() =>
      'PlanSentence($title, day: $day, nights: $nights, $start–$end'
      '${isAllDay ? ', all day' : ''}${isEitherHalf ? ', either half' : ''}'
      '${repeats ? ', repeats' : ''})';
}

/// Which hours a word before one stands for.
enum _Part {
  morning(['오전', '아침', '새벽', 'am']),
  noon(['낮', '점심']),
  afternoon(['오후', '저녁', 'pm']),
  night(['밤']);

  const _Part(this.words);

  final List<String> words;

  static _Part? of(String? word) {
    if (word == null) return null;
    final small = word.toLowerCase();
    return values.where((part) => part.words.contains(small)).firstOrNull;
  }
}

/// An hour as it was written, before it is known which half of the day it is
/// in.
typedef _Clock = ({_Part? part, int hour, int minute, bool isFull});

class _Reader {
  _Reader(String text, this.today, this.month)
    : _left = ' ${text.replaceAll(_tildes, '~')} '.replaceAll(_spaces, ' ');

  final DateTime today;
  final DateTime month;

  /// What has not been understood yet, with a space at both ends.
  String _left;

  DateTime? _day;
  int? _nights;
  int? _start;
  int? _end;
  bool _isAllDay = false;
  bool _isEitherHalf = false;

  static final _tildes = RegExp('[～〜∼˜]');
  static final _spaces = RegExp(r'\s+');

  /// Nobody is away for longer in one sentence; a longer stretch is two
  /// numbers that do not belong together.
  static const _mostNights = 30;

  /// A date further back than this is the one of next year.
  static const _pastDays = 90;

  /// Where a word ends.
  static const _edge = r'(?=[\s,.!?)\]])';

  /// Between the two ends of a stretch.
  static const _to = r'\s?(?:부터|에서|~|-|–|—)\s?';

  /// A weekday beside a date only repeats it, or tells which month is meant.
  static const _named = r'(?:\s?\(([월화수목금토일])(?:요일)?\)|\s([월화수목금토일])요일)?';
  static const _alsoNamed = r'(?:\s?\([월화수목금토일](?:요일)?\))?';

  /// Particles after a day.
  static const _after = '(?:에는|에|은|부터|까지|날)?$_edge';

  static const _weekdays = '월화수목금토일';

  static final _often = RegExp(r'(?<=\s)(?:매일|매주|격주|매달|매월|매년|매해)|마다(?=\s)');

  PlanSentence read() {
    final repeats = _often.hasMatch(_left);
    // How long comes first: ‘3일 동안’ is no third of a month.
    _readLength();
    _readDays();
    _readWholeDay();
    if (!_isAllDay) _readTimes();
    return PlanSentence(
      title: _title(),
      day: _day,
      nights: _nights,
      start: _start,
      end: _end,
      isAllDay: _isAllDay,
      isEitherHalf: _isEitherHalf,
      repeats: repeats,
    );
  }

  /// Takes the first of what [pattern] finds out of the sentence that [take]
  /// can make sense of.
  bool _cut(String pattern, bool Function(RegExpMatch match) take) {
    final found = RegExp(pattern, caseSensitive: false).allMatches(_left);
    for (final match in found) {
      if (!take(match)) continue;
      _left =
          '${_left.substring(0, match.start)} ${_left.substring(match.end)}';
      return true;
    }
    return false;
  }

  // How long -----------------------------------------------------------------

  static const _counted = {
    '하루': 1,
    '이틀': 2,
    '사흘': 3,
    '나흘': 4,
    '닷새': 5,
    '엿새': 6,
    '일주일': 7,
    '열흘': 10,
    '보름': 15,
  };

  static final _countedWords = '(${_counted.keys.join('|')})';

  bool _stay(int days) {
    if (days < 1 || days > _mostNights + 1) return false;
    _nights = days - 1;
    return true;
  }

  void _readLength() =>
      _cut(r'(?<!\d)(\d{1,2})박(?:\s?\d{1,2}일)?(?=\D)', (match) {
        final nights = int.parse(match[1]!);
        return nights > 0 && _stay(nights + 1);
      }) ||
      _cut(
        '(?<!\\d)(\\d{1,2})일(?:\\s?동안|간)$_edge',
        (match) => _stay(int.parse(match[1]!)),
      ) ||
      _cut(
        '(?<=\\s)$_countedWords(?:\\s?동안|간)$_edge',
        (match) => _stay(_counted[match[1]]!),
      ) ||
      _cut(
        r'(?<=\s)(이틀|사흘|나흘|닷새)(?=\s(?!뒤|후|전|째|마다))',
        (match) => _stay(_counted[match[1]]!),
      );

  // Which days ---------------------------------------------------------------

  static DateTime? _dateOf(int year, int month, int day) {
    final date = DateTime.utc(year, month, day);
    return month <= 12 && date.day == day ? date : null;
  }

  /// [day] of [month], in the year where it is next, or where it has only just
  /// been.
  DateTime? _dateIn(int month, int day, {int? year}) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (year != null) return _dateOf(year, month, day);
    // The 29th of February is not there every year.
    for (var year = today.year; year <= today.year + 4; year++) {
      final date = _dateOf(year, month, day);
      if (date != null && today.difference(date).inDays <= _pastDays) {
        return date;
      }
    }
    return null;
  }

  /// The next day of that number, first of all in the month one looks at. The
  /// [weekday] that was named with it tells which month is meant.
  DateTime? _dayAhead(int day, {String? weekday}) {
    if (day < 1 || day > 31) return null;
    final days = [
      ?_dateOf(month.year, month.month, day),
      for (var i = 0; i < 4; i++)
        if (DateTime.utc(today.year, today.month + i) case final first)
          ?_dateOf(first.year, first.month, day),
    ].where((date) => !date.isBefore(today));
    final number = weekday == null ? null : _weekdays.indexOf(weekday) + 1;
    return days.where((date) => date.weekday == number).firstOrNull ??
        days.firstOrNull;
  }

  bool _at(DateTime? day) {
    if (day == null) return false;
    _day = day;
    return true;
  }

  bool _between(DateTime? from, DateTime? to) {
    if (from == null || to == null) return false;
    final nights = to.difference(from).inDays;
    if (nights < 0 || nights > _mostNights) return false;
    _day = from;
    _nights = nights;
    return true;
  }

  DateTime _ahead(int days) => today.add(Duration(days: days));

  DateTime get _monday => _ahead(1 - today.weekday);

  static int? _year(String? digits) => switch (digits?.length) {
    4 => int.parse(digits!),
    2 => 2000 + int.parse(digits!),
    _ => null,
  };

  void _readDays() =>
      _readStretch() ||
      _readDate() ||
      _readDaysAway() ||
      _readDayOfMonth() ||
      _readWeekday();

  /// `12월 24일부터 26일까지`, `12/24~12/26`, `24~26일`.
  bool _readStretch() {
    bool between(RegExpMatch match) {
      final from = _dateIn(
        int.parse(match[2]!),
        int.parse(match[3]!),
        year: _year(match[1]),
      );
      if (from == null) return false;
      final day = int.parse(match[7]!);
      if (match[6] == null) {
        return _between(from, _dateOf(from.year, from.month, day));
      }
      // Past the end of the year it goes on in the next.
      final month = int.parse(match[6]!);
      return _between(
        from,
        _dateIn(month, day, year: from.year + (month < from.month ? 1 : 0)),
      );
    }

    return _cut(
          '(?<!\\d)(?:(\\d{4}|\\d{2})년\\s?)?(\\d{1,2})월\\s?(\\d{1,2})일?$_named'
          '$_to(?:(\\d{1,2})월\\s?)?(\\d{1,2})일$_alsoNamed(?:까지)?',
          between,
        ) ||
        _cut(
          '(?<![\\d/.])(?:(\\d{4})/)?(\\d{1,2})/(\\d{1,2})$_named'
          '$_to(?:(\\d{1,2})/)?(\\d{1,2})일?$_alsoNamed(?:까지)?$_edge',
          between,
        ) ||
        _cut('(?<![\\d월/.:])(\\d{1,2})일?$_named'
            '$_to(\\d{1,2})일$_alsoNamed(?:까지)?$_edge', (match) {
          final from = _dayAhead(
            int.parse(match[1]!),
            weekday: match[2] ?? match[3],
          );
          if (from == null) return false;
          final day = int.parse(match[4]!);
          final first = DateTime.utc(
            from.year,
            from.month + (day < from.day ? 1 : 0),
          );
          return _between(from, _dateOf(first.year, first.month, day));
        });
  }

  /// `2027년 1월 8일`, `1월 8일`, `내년 3월 2일`, `1/8`, `2027.1.8`.
  bool _readDate() =>
      _cut(
        '(?<!\\d)(?:(\\d{4}|\\d{2})년\\s?|(올해|내년)\\s?)?'
        '(\\d{1,2})월\\s?(\\d{1,2})일$_named$_after',
        (match) => _at(
          _dateIn(
            int.parse(match[3]!),
            int.parse(match[4]!),
            year: switch (match[2]) {
              '올해' => today.year,
              '내년' => today.year + 1,
              _ => _year(match[1]),
            },
          ),
        ),
      ) ||
      _cut(
        '(?<=[\\s(])(\\d{4})([-./])(\\d{1,2})\\2(\\d{1,2})\\.?$_named$_after',
        (match) => _at(
          _dateIn(
            int.parse(match[3]!),
            int.parse(match[4]!),
            year: int.parse(match[1]!),
          ),
        ),
      ) ||
      _cut(
        '(?<=[\\s(])(\\d{1,2})/(\\d{1,2})$_named$_after',
        (match) => _at(_dateIn(int.parse(match[1]!), int.parse(match[2]!))),
      ) ||
      // ‘물 1.5 리터’ is no fifth of January: only where a sentence begins.
      _cut(
        '^\\s(\\d{1,2})\\.\\s?(\\d{1,2})\\.?$_named$_after',
        (match) => _at(_dateIn(int.parse(match[1]!), int.parse(match[2]!))),
      );

  static const _daysAway = {
    '그저께': -2,
    '그제': -2,
    '어제': -1,
    '오늘': 0,
    '내일모레': 2,
    '내일': 1,
    '모레': 2,
    '글피': 3,
  };

  static const _monthsAway = {'한': 1, '두': 2, '세': 3, '석': 3, '네': 4, '넉': 4};

  /// The same day so many months on, or the last where there is no such day.
  DateTime _monthsAhead(int months) {
    final first = DateTime.utc(today.year, today.month + months);
    return _dateOf(first.year, first.month, today.day) ??
        DateTime.utc(first.year, first.month + 1, 0);
  }

  /// `내일`, `사흘 뒤`, `2주 뒤`, `6개월 뒤`.
  bool _readDaysAway() {
    const later =
        r'\s?(?:뒤|후)(?:에|부터)?'
        '$_edge';
    return _cut(
          '(?<=\\s)(${_daysAway.keys.join('|')})$_after',
          (match) => _at(_ahead(_daysAway[match[1]]!)),
        ) ||
        _cut(
          '(?<!\\d)(\\d{1,2})(일|주)(?:일)?$later',
          (match) =>
              _at(_ahead(int.parse(match[1]!) * (match[2] == '주' ? 7 : 1))),
        ) ||
        _cut(
          '(?<=\\s)$_countedWords$later',
          (match) => _at(_ahead(_counted[match[1]]!)),
        ) ||
        _cut(
          '(?<=\\s)(?:(\\d{1,2})\\s?(?:개월|달)'
          '|(${_monthsAway.keys.join('|')})\\s?달)$later',
          (match) => _at(
            _monthsAhead(
              match[1] == null ? _monthsAway[match[2]]! : int.parse(match[1]!),
            ),
          ),
        );
  }

  /// `24일`, `다음 달 3일`.
  bool _readDayOfMonth() =>
      _cut('(?<=\\s)(이번|다음|담|다다음)\\s?달\\s?(\\d{1,2})일$_named$_after', (match) {
        final first = DateTime.utc(
          today.year,
          today.month +
              switch (match[1]) {
                '이번' => 0,
                '다다음' => 2,
                _ => 1,
              },
        );
        return _at(_dateOf(first.year, first.month, int.parse(match[2]!)));
      }) ||
      _cut(
        '(?<![\\d월/.:])(\\d{1,2})일$_named$_after',
        (match) =>
            _at(_dayAhead(int.parse(match[1]!), weekday: match[2] ?? match[3])),
      );

  /// `금요일`, `다음 주 금요일`, `담주 금욜`, `이번 주말`.
  bool _readWeekday() {
    int weeks(String? word) => switch (word) {
      '다다음' => 2,
      '다음' || '담' => 1,
      _ => 0,
    };
    DateTime dayIn(String? word, int index) =>
        _monday.add(Duration(days: index + 7 * weeks(word)));

    return _cut('(?<=\\s)(?:(다다음|다음|담|이번)\\s?주?\\s?)?(?:돌아오는\\s|오는\\s)?'
            '([$_weekdays])(?:요일|욜)$_after', (match) {
          final day = dayIn(match[1], _weekdays.indexOf(match[2]!));
          // Without a word the one to come.
          return _at(
            match[1] == null && day.isBefore(today)
                ? day.add(const Duration(days: 7))
                : day,
          );
        }) ||
        // With the week before it the first letter will do.
        _cut(
          '(?<=\\s)(다다음|다음|담|이번)\\s?주\\s?([$_weekdays])$_edge',
          (match) => _at(dayIn(match[1], _weekdays.indexOf(match[2]!))),
        ) ||
        _cut('(?<=\\s)(?:(다다음|다음|담|이번)\\s?주?\\s?)?주말$_after', (match) {
          final saturday = dayIn(match[1], 5);
          if (!saturday.isBefore(today)) return _at(saturday);
          // On a Sunday this weekend is still today.
          return _at(
            match[1] == null ? saturday.add(const Duration(days: 7)) : today,
          );
        });
  }

  // What time ----------------------------------------------------------------

  void _readWholeDay() =>
      _cut('(?<=\\s)(?:하루\\s?)?종일$_edge', (_) => _isAllDay = true);

  static const _hours = {
    '한': 1,
    '두': 2,
    '세': 3,
    '네': 4,
    '다섯': 5,
    '여섯': 6,
    '일곱': 7,
    '여덟': 8,
    '아홉': 9,
    '열한': 11,
    '열두': 12,
    '열': 10,
  };

  static const _parts = '오전|오후|아침|새벽|낮|점심|저녁|밤';

  /// `저녁 7시 30분`, `일곱시 반`, `19:30`, `pm 7:30`.
  static final _time =
      '(?:($_parts|am|pm)\\s?)?(?:'
      '(?<![\\d:])(\\d{1,2})시(?:\\s?(\\d{1,2})분|\\s?(반))?'
      '|(?<![\\d:])(\\d{1,2}):(\\d{2})(?!\\d)'
      '|(?:(?<![가-힣])|(?<=$_parts))(${_hours.keys.join('|')})\\s?시'
      '(?:\\s?(\\d{1,2})분|\\s?(반))?'
      ')(?:\\s?(am|pm)(?![a-z]))?';

  /// How many groups [_time] has.
  static const _groups = 10;

  static const _ends = '(?:\\s?정각|쯤|경)?(?:에는|에|부터|까지)?$_edge';

  _Clock? _clockIn(RegExpMatch match, [int before = 0]) {
    String? group(int index) => match[before + index];
    final digits = group(2) ?? group(5);
    final hour = digits == null ? _hours[group(7)] : int.parse(digits);
    final minute = group(4) != null || group(9) != null
        ? 30
        : int.parse(group(3) ?? group(6) ?? group(8) ?? '0');
    if (hour == null || minute > 59 || hour * 60 + minute > 24 * 60) {
      return null;
    }
    return (
      part: _Part.of(group(1) ?? group(10)),
      hour: hour,
      minute: minute,
      // ‘07:30’ is written as on a clock of 24 hours.
      isFull: hour > 12 || (digits?.startsWith('0') ?? false),
    );
  }

  /// Minutes after midnight, null where nothing says which half of the day it
  /// is in.
  static int? _minuteOf(_Clock clock) {
    final (:part, :hour, :minute, :isFull) = clock;
    if (isFull) return hour * 60 + minute;
    final inDay = switch (part) {
      null => null,
      _Part.morning => hour % 12,
      _Part.noon => hour >= 10 ? hour : hour + 12,
      _Part.afternoon => hour % 12 + 12,
      // ‘밤 12시’ and ‘밤 1시’ are in the night this day ends with.
      _Part.night => hour == 12 || hour < 6 ? hour % 12 + 24 : hour + 12,
    };
    return inDay == null ? null : inDay * 60 + minute;
  }

  /// Hours people keep in the morning as well as in the evening.
  static bool _isOpen(_Clock clock) =>
      _minuteOf(clock) == null && clock.hour >= 6 && clock.hour <= 11;

  static final _evening = RegExp(r'(?<=\s)(?:저녁|밤|디너|심야|야식|술(?=\s|자리|약속))|회식');
  static final _morning = RegExp(r'(?<=\s)(?:아침|오전|새벽|브런치|조식|조조)');

  /// The half of the day most appointments at that hour are in, or the one the
  /// rest of the sentence is about, as in ‘저녁 약속 8시’.
  int _likely(_Clock clock) {
    final (hour: hour, :minute, part: _, isFull: _) = clock;
    final isLate = switch (_isOpen(clock)) {
      true when _evening.hasMatch(_left) => true,
      true when _morning.hasMatch(_left) => false,
      _ => hour <= 7,
    };
    return (isLate ? hour + 12 : hour) * 60 + minute;
  }

  /// The first time [clock] can mean after [from].
  static int _next(_Clock clock, int from) {
    final given = _minuteOf(clock);
    if (given != null) return given <= from ? given + 24 * 60 : given;
    var minute = clock.hour % 12 * 60 + clock.minute;
    while (minute <= from) {
      minute += 12 * 60;
    }
    return minute;
  }

  bool _from(_Clock? first, _Clock? second) {
    if (first == null || second == null) return false;
    final given = _minuteOf(first);
    final until = _minuteOf(second);
    if (given == null && until != null) {
      // ‘6시부터 오전 11시까지’ begins in the morning as well.
      final early = first.hour % 12 * 60 + first.minute;
      _start = early + 12 * 60 < until ? early + 12 * 60 : early;
    } else {
      _start = given ?? _likely(first);
    }
    // Over several days it ends on another than it began.
    _end = (_nights ?? 0) > 0
        ? until ?? _likely(second)
        : _next(second, _start!);
    return true;
  }

  void _readTimes() {
    final isStretch =
        _cut(
          '$_time$_to$_time$_ends',
          (match) => _from(_clockIn(match), _clockIn(match, _groups)),
        ) ||
        // `2~4시`, `오후 2-4시`
        _cut('(?:($_parts)\\s?)?(?<![\\d:/])(\\d{1,2})$_to(\\d{1,2})시$_ends', (
          match,
        ) {
          _Clock? at(String digits, String? part) {
            final hour = int.parse(digits);
            if (hour > 24) return null;
            return (
              part: _Part.of(part),
              hour: hour,
              minute: 0,
              isFull: hour > 12 || digits.startsWith('0'),
            );
          }

          return _from(at(match[2]!, match[1]), at(match[3]!, null));
        });
    if (isStretch) return;
    bool begin(_Clock? clock) {
      if (clock == null) return false;
      _start = _minuteOf(clock) ?? _likely(clock);
      _isEitherHalf =
          _isOpen(clock) &&
          !_evening.hasMatch(_left) &&
          !_morning.hasMatch(_left);
      return true;
    }

    final isTime =
        _cut('$_time$_ends', (match) => begin(_clockIn(match))) ||
        _cut('(?<![\\d:])(\\d{1,2})\\s?(am|pm)$_edge', (match) {
          final hour = int.parse(match[1]!);
          if (hour < 1 || hour > 12) return false;
          return begin((
            part: _Part.of(match[2]),
            hour: hour,
            minute: 0,
            isFull: false,
          ));
        }) ||
        _cut('(?<=\\s)정오$_ends', (_) {
          _start = 12 * 60;
          return true;
        });
    if (!isTime || (_nights ?? 0) > 0) return;
    _cut('(?<!\\d)(\\d{1,2})시간(?:\\s?(\\d{1,2})분|\\s?(반))?(?:\\s?동안)?$_edge', (
      match,
    ) {
      final length =
          int.parse(match[1]!) * 60 +
          (match[3] == null ? int.parse(match[2] ?? '0') : 30);
      if (length == 0 || length > 24 * 60) return false;
      _end = _start! + length;
      return true;
    });
  }

  // What is left -------------------------------------------------------------

  static final _loose = RegExp(
    r'^(?:(?:에|부터|까지|쯤)(?=\s)|[\s,.~·\-])+'
    r'|(?:\s(?:에|부터|까지|쯤)(?=\s)|[\s,~·\-])+$',
  );

  String _title() => _left
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), ' ')
      .replaceAll(_spaces, ' ')
      .replaceAll(' ,', ',')
      .replaceAll(_loose, '');
}
