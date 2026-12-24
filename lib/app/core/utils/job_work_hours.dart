import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';

/// The part of the day a shift covers.
enum ShiftTime {
  day('D', '데이'),
  evening('E', '이브닝'),
  night('N', '나이트');

  const ShiftTime(this.letter, this.label);

  /// What a duty roster writes for it.
  final String letter;
  final String label;
}

/// One stretch of work in a day, as a posting gives it.
class JobShift {
  const JobShift(this.name, this.start, this.end);

  /// What the posting calls it, such as `데이` or `월–금`, or empty when it
  /// gives only the times.
  final String name;

  /// Minutes from midnight. An [end] on the next day counts on past 1440.
  final int start;
  final int end;

  int get minutes => end - start;

  /// The longest a night on call lasts.
  static const _nightOnCall = 17 * 60;

  ShiftTime get time {
    switch (name) {
      case '데이':
        return ShiftTime.day;
      case '이브닝':
        return ShiftTime.evening;
      case '나이트' || '야간':
        return ShiftTime.night;
    }
    final middle = (start + end) ~/ 2 % _dayMinutes;
    if (middle >= 5 * 60 && middle < 16 * 60) return ShiftTime.day;
    if (middle >= 16 * 60 && middle < 21 * 60 + 30) return ShiftTime.evening;
    return ShiftTime.night;
  }

  /// Every shift of a roster it takes up: two for the "EN" that goes on from
  /// the evening through the night.
  Set<ShiftTime> get times =>
      name == 'EN' ? const {ShiftTime.evening, ShiftTime.night} : {time};

  /// Whether [name] says which days have these hours, as in `월–금`.
  bool get isWeekdays =>
      isWeekend ||
      name == '평일' ||
      name.endsWith('요일') ||
      RegExp(r'^[월화수목금토일]([–·][월화수목금토일])+$').hasMatch(name);

  bool get isWeekend => const {'토요일', '일요일', '주말', '토·일', '토–일'}.contains(name);

  /// `07:00 – 15:00`
  String get range => '${clock(start)} – ${clock(end)}';

  /// `오전 7시부터 오후 3시까지`. A shift longer than a night says that it ends on
  /// the next day, which its times alone would not tell.
  String get spokenRange {
    final next = minutes > _nightOnCall ? '다음 날 ' : '';
    return '${spoken(start)}부터 $next${spoken(end)}까지';
  }

  /// `07:00`, and `24:00` for the midnight a shift ends at.
  static String clock(int minutes) {
    final inDay = minutes == _dayMinutes ? minutes : minutes % _dayMinutes;
    final hour = (inDay ~/ 60).toString().padLeft(2, '0');
    return '$hour:${(inDay % 60).toString().padLeft(2, '0')}';
  }

  /// `오전 7시`, `오후 10시 30분`, `낮 12시`, `밤 12시`
  static String spoken(int minutes) {
    final inDay = minutes % _dayMinutes;
    final hour = inDay ~/ 60;
    final part = switch (hour) {
      0 => '밤',
      12 => '낮',
      < 12 => '오전',
      _ => '오후',
    };
    final minute = inDay % 60;
    return '$part ${hour % 12 == 0 ? 12 : hour % 12}시'
        '${minute == 0 ? '' : ' $minute분'}';
  }

  @override
  bool operator ==(Object other) =>
      other is JobShift &&
      other.name == name &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(name, start, end);

  @override
  String toString() => name.isEmpty ? range : '$name $range';
}

const _dayMinutes = 24 * 60;

/// What the shifts of a ward are called.
const _ofWard = {'데이', '이브닝', '나이트'};

/// How a job's shifts are arranged.
enum JobShiftPattern {
  three('3교대'),
  two('2교대'),
  dayEvening('데이·이브닝'),
  eveningNight('이브닝·나이트'),
  dayNight('주간·야간'),

  /// Day, evening and night shifts, not said to rotate through all three.
  allShifts('데이·이브닝·나이트'),
  day('데이'),
  evening('이브닝'),
  night('나이트'),
  rotating('교대'),
  daytime('주간'),
  regular('상근');

  const JobShiftPattern(this.label);

  final String label;

  /// Whether the work takes more than one set of hours.
  bool get takesTurns => switch (this) {
    three || two || dayEvening || eveningNight || dayNight || allShifts => true,
    _ => false,
  };

  /// Whether it takes the nurse through the night.
  bool get hasNights => switch (this) {
    three || two || eveningNight || dayNight || allShifts || night => true,
    _ => false,
  };

  /// Whether the hours themselves tell more, as with "상근".
  bool get saysLess => this == regular || this == daytime;
}

/// A posting's working hours, read out of what the employer typed.
///
/// Employers write them every which way, so [shifts] is filled in only when
/// every time in the text was understood. Otherwise it stays empty and the
/// page shows [text] as it is.
class JobWorkHours {
  const JobWorkHours({
    this.shifts = const [],
    this.patterns = const [],
    this.isDedicated = false,
    this.daysPerWeek,
    this.hoursPerWeek,
    this.monthlyOffs,
    this.monthlyNights,
    this.tellsOffs = false,
    this.tellsNights = false,
    this.text,
    this.isUnclear = false,
    this.otherwise,
  });

  final List<JobShift> shifts;

  /// How the work rotates, in the posting's order. More than one when it is
  /// hiring for more than one.
  final List<JobShiftPattern> patterns;

  /// Whether the job keeps to one shift ("나이트 전담", "N keep").
  final bool isDedicated;

  final int? daysPerWeek;

  /// Average hours a week, as written: `40`.
  final String? hoursPerWeek;

  /// Days off and night shifts a month, as written: `9`, `8~10`.
  final String? monthlyOffs;
  final String? monthlyNights;

  /// Whether the posting says how many there are at all, if not in one number:
  /// "OFF 토·일·공휴일 개수", "1~3년차 N6개, 4~6년차 N5개".
  final bool tellsOffs;
  final bool tellsNights;

  /// The employer's own words, or null when [shifts] already says it all.
  final String? text;

  /// Whether [text] is one stretch of hours that cannot be all of the job's,
  /// such as nine to six for a job that is said to rotate.
  final bool isUnclear;

  /// The posting's own words, where they tell of other hours than were
  /// registered, of nights for a job registered for the day, or of none for
  /// one registered with nights.
  final String? otherwise;

  /// Whether [otherwise] goes against what the rest of this says, and does not
  /// only fill it in.
  bool get isInDoubt =>
      otherwise != null &&
      !isUnclear &&
      (shifts.isNotEmpty || patterns.isNotEmpty && text == null);

  /// Whether it says when the work starts and ends, drawn or in [text].
  bool get tellsTimes =>
      shifts.isNotEmpty ||
      !isUnclear &&
          (text?.contains(RegExp(r'\d\s*(?:시(?!간)|[:;]\s*\d)')) ?? false);

  bool get _keepsHours => patterns.every((it) => it.saysLess);

  /// Whether all there is to tell is the days or the hours a week.
  bool get isOnlyWeek =>
      shifts.isEmpty && patterns.isEmpty && text == null && week.isNotEmpty;

  /// The answer in a few words: `3교대`, `나이트 전담`, `09:00 – 18:00`,
  /// `주 40시간`. Null when only [text] can tell.
  String? get summary {
    if (_keepsHours) {
      if (weekdayShift case final shift?) return shift.range;
      if (shifts.isNotEmpty) {
        return shifts.every((shift) => shift.isWeekdays)
            ? '요일마다 달라요'
            : '시간대 ${shifts.length}가지';
      }
    }
    return isOnlyWeek ? week.join(' · ') : patternText;
  }

  /// The same answer in a sentence: `데이·이브닝·나이트 3교대예요`,
  /// `나이트 전담이에요`, `오전 9시부터 오후 6시까지 일해요`.
  String get headline {
    if (isInDoubt) return '근무 시간은 확인이 필요해요';
    if (_keepsHours) {
      if (weekdayShift case final shift?) {
        final hours = shift.spokenRange;
        return worksSaturdays ? '$hours, 토요일에도 일해요' : '$hours 일해요';
      }
      if (shifts.isNotEmpty) {
        return shifts.every((shift) => shift.isWeekdays)
            ? '요일마다 근무 시간이 달라요'
            : '근무 시간대가 ${shifts.length}가지예요';
      }
    }
    final pattern = patternText;
    if (isOnlyWeek) return '${week.join(', ')} 일해요';
    if (pattern == null) return '공고에 이렇게 적혀 있어요';
    if (patterns.length > 2) return '$pattern가 있어요';
    if (patterns.length == 2 || isDedicated) {
      return '$pattern${KoreanParticle.isA(pattern)}';
    }
    final only = patterns.single;
    if (only == JobShiftPattern.three && shifts.length == 3) {
      return '데이·이브닝·나이트 3교대예요';
    }
    return '${only.label}${KoreanParticle.by(only.label)} 일해요';
  }

  /// `3교대`, `나이트 전담`, `데이·이브닝 근무`, `3교대 또는 나이트 전담`,
  /// `3교대 등 4가지 근무`
  String? get patternText {
    String text(JobShiftPattern pattern) => switch (pattern) {
      JobShiftPattern.three ||
      JobShiftPattern.two ||
      JobShiftPattern.regular => pattern.label,
      JobShiftPattern.day ||
      JobShiftPattern.evening ||
      JobShiftPattern.night when isDedicated => '${pattern.label} 전담',
      _ => '${pattern.label} 근무',
    };

    return switch (patterns) {
      [] => null,
      [final only] => text(only),
      [final first, final second] => '${first.label} 또는 ${text(second)}',
      _ => '${patterns.first.label} 등 ${patterns.length}가지 근무',
    };
  }

  /// The hours of an ordinary weekday, when the job has just one set of them.
  JobShift? get weekdayShift {
    if (shifts.isEmpty) return null;
    if (shifts.length == 1) return shifts.single;
    final weekdays = [
      for (final shift in shifts)
        if (!shift.isWeekend) shift,
    ];
    return weekdays.length == 1 ? weekdays.single : null;
  }

  /// Whether Saturdays have hours of their own.
  bool get worksSaturdays =>
      shifts.length > 1 && shifts.any((shift) => shift.name == '토요일');

  /// `주 5일`, `주 40시간`
  List<String> get week => [
    if (daysPerWeek case final days?) '주 $days일',
    if (hoursPerWeek case final hours?) '주 $hours시간',
  ];

  /// Reads [raw], the posting's hours. [title] often names the shift a job
  /// keeps to when the hours list them all or say nothing. [duties] may list
  /// the shifts where the hours were left at nine to six. How many days off
  /// and nights a month has can be anywhere, [alsoTyped] with the rest: "연봉
  /// 4,700만원(월 N 6개 기준)".
  static JobWorkHours? parse(
    String raw, {
    String title = '',
    String duties = '',
    String alsoTyped = '',
  }) {
    var text = _normalize(raw);

    // Work24 wraps what the employer typed in "평일 : …, 주 5일 근무,
    // 평균근무시간 : 40", for night shifts too.
    String? hours;
    int? days;
    text = text.replaceFirstMapped(
      RegExp(r'\s*,\s*평균근무시간\s*:\s*([\d.]+)\s*$'),
      (match) {
        hours = match[1]!.replaceFirst(RegExp(r'\.0*$'), '');
        return '';
      },
    );
    text = text.replaceFirstMapped(RegExp(r'\s*,\s*주\s*(\d)일\s*근무\s*$'), (
      match,
    ) {
      days = int.parse(match[1]!);
      return '';
    });
    text = text.replaceFirst(RegExp(r'^\s*평일\s*:\s*(?=\S)'), '').trim();
    text = text
        .replaceFirst(RegExp(r'^평일\s*:?\s*$'), '')
        .replaceAll(RegExp(r'\(근무\s*시간\)\s*:?\s*'), '');
    if (JobText.clean(text).isEmpty) text = '';
    var (patterns, isDedicated) = _patternsIn(title);

    days ??= switch (RegExp(r'주\s*([1-7])\s*일(?!\s*(?:휴|off))')
        .firstMatch(text)) {
      final match? => int.parse(match[1]!),
      null => null,
    };
    hours ??= RegExp(r'주\s*(\d{2})\s*시간').firstMatch(text)?[1];

    final reading = _Reading(text, days: days)..run();
    var shifts = _named(reading.shifts);
    final (written, writtenDedicated) = _patternsIn(text);
    // What is left to tell once the shifts are drawn.
    var others = reading.others;
    final elsewhere = _normalize(duties);
    // A posting for some jobs on shifts and some not cannot be told apart.
    if (reading.isUnderstood &&
        shifts.length < 2 &&
        !_regular.hasMatch(elsewhere)) {
      if (_listedIn(elsewhere, shifts, days) case (final listed, final more)?) {
        shifts = listed;
        others = [...others, ...more];
      } else if (written.isEmpty &&
          patterns.every((it) => it == JobShiftPattern.rotating)) {
        final turns = _turnsIn(elsewhere);
        if (turns.isNotEmpty) patterns = turns;
      }
    }

    // "간호사 2명, E-keep 간호사 1명": the hours are the others' too.
    if (isDedicated && patterns.length == 1 && _hiresOthers(title)) {
      patterns = {
        ..._patternsOf(shifts, keepsApart: false),
        ...patterns,
      }.toList();
    }
    // The title is about this very job; its hours may be the whole ward's.
    final only = _only(patterns, shifts);
    final isNarrowed = only != null && only.length < shifts.length;
    if (only == null) {
      patterns = const [];
      isDedicated = false;
    } else {
      shifts = only;
    }
    if (patterns.isEmpty ||
        patterns.every((it) => it == JobShiftPattern.rotating)) {
      final byHours = _patternsOf(
        shifts,
        keepsApart: isDedicated || writtenDedicated,
      );
      final byWeekday = shifts.any((shift) => shift.isWeekdays);
      if (byHours.isNotEmpty) {
        patterns = byHours;
        isDedicated = writtenDedicated && shifts.length == 1;
      } else if (byWeekday && !written.any((it) => it.takesTurns)) {
        patterns = const [];
      } else if (byWeekday || patterns.isEmpty) {
        patterns = written;
        isDedicated = writtenDedicated;
      }
    }
    // A ward on shifts and a clinic on weekdays, in one posting.
    if (reading.hasWeekdayHours &&
        !patterns.contains(JobShiftPattern.regular) &&
        patterns.any((it) => it.takesTurns) &&
        written.any((it) => it.takesTurns)) {
      patterns = [...patterns, JobShiftPattern.regular];
      if (shifts.every((shift) => shift.isWeekdays)) shifts = const [];
    }
    // One set of hours cannot be all of a job that takes turns, nor the
    // default nine to six the hours of a night nurse.
    final isPart =
        shifts.length == 1 &&
        (patterns.any((it) => it.takesTurns) ||
            patterns.length == 1 &&
                patterns.single == JobShiftPattern.night &&
                shifts.single.time != ShiftTime.night);
    final range = shifts.isEmpty ? '' : shifts.first.range;
    shifts = isPart ? const [] : _inOrder(shifts);

    final all = '$text\n$elsewhere\n${_normalize(alsoTyped)}'.replaceAllMapped(
      _nightsAndOffs,
      (match) => '나이트 ${match[1]}개, 오프 ${match[2]}개',
    );
    final (offs, countsOffs) = _countIn(all, _offs, min: 6, max: 16);
    final (counted, tellsNights) = _countIn(all, _nights, min: 3, max: 9);
    final nights = patterns.any((it) => it == JobShiftPattern.night)
        ? null
        : counted;
    final more = [
      for (final (line, rest) in others)
        if (_Reading.saysMore(
          _without([
            if (offs != null) ..._offs,
            if (nights != null) ..._nights,
          ], rest),
          days: days,
          isDrawn: shifts.isNotEmpty,
        ))
          line,
    ];
    final isUnclear = isPart && reading.others.isEmpty;
    // Where the hours are not drawn, or not all of them, the posting's own
    // words have to tell.
    final isWhole =
        isNarrowed ||
        (shifts.isEmpty
            ? reading.shifts.isNotEmpty ||
                  !written.every(patterns.contains) ||
                  !reading.isUnderstood && more.isNotEmpty
            : written.any((it) => !it.saysLess && !patterns.contains(it)));
    final said = isUnclear
        ? range
        : isWhole
        ? text
        : more.join('\n');
    if (patterns.isEmpty && shifts.isEmpty && said.isEmpty) {
      patterns = _patternsTyped(_normalize(alsoTyped));
    }
    if (said.isEmpty &&
        shifts.isEmpty &&
        patterns.isEmpty &&
        days == null &&
        hours == null) {
      return null;
    }

    return JobWorkHours(
      shifts: shifts,
      patterns: patterns,
      isDedicated: isDedicated,
      daysPerWeek: days,
      hoursPerWeek: hours,
      monthlyOffs: offs,
      monthlyNights: nights,
      tellsOffs: countsOffs || _offsInWords.hasMatch(all),
      tellsNights: tellsNights,
      text: said.isEmpty ? null : said,
      isUnclear: isUnclear,
      otherwise: _otherwise(
        elsewhere,
        text,
        known: [
          ...shifts,
          ...reading.shifts,
          for (final (_, _, shift) in _Reading.stretchesIn(text)) shift,
        ],
        isByDay:
            patterns.every((it) => it.saysLess || it == JobShiftPattern.day) &&
            shifts.every((shift) => shift.time == ShiftTime.day) &&
            (shifts.isNotEmpty || patterns.isNotEmpty),
        hasNights:
            patterns.any((pattern) => pattern.hasNights) ||
            shifts.any((shift) => shift.time == ShiftTime.night),
      ),
    );
  }

  /// What [duties] tell of the hours that [registered] does not, whose shifts
  /// are [known]: other times, nights for a job that [isByDay], or none for
  /// one that [hasNights].
  static String? _otherwise(
    String duties,
    String registered, {
    required List<JobShift> known,
    required bool isByDay,
    required bool hasNights,
  }) {
    if (known.isNotEmpty) {
      // "D.06:40~16:10" is there, if not where a shift was looked for.
      final times = {
        for (final match in RegExp(
          r'(\d{1,2})\s*[:;]\s*(\d{2})',
        ).allMatches(registered))
          (int.parse(match[1]!) * 60 + int.parse(match[2]!)) %
              (_dayMinutes ~/ 2),
      };
      bool isThere(int minutes) => times.contains(minutes % (_dayMinutes ~/ 2));
      for (final (line, match, shift) in _Reading.stretchesIn(duties)) {
        if (_notOfWork.hasMatch(line) ||
            known.any((it) => it.start == shift.start && it.end == shift.end) ||
            isThere(shift.start) && isThere(shift.end)) {
          continue;
        }
        return JobText.quote(line, match);
      }
    }
    if (isByDay) {
      final asked = _nightsToo.firstMatch(registered);
      if (asked != null) return JobText.quote(registered, asked);
    }
    final match = isByDay
        ? _byNight.firstMatch(duties)
        : hasNights
        ? _withoutNights.firstMatch(duties)
        : null;
    return match == null ? null : JobText.quote(duties, match);
  }

  /// Times that are not those of the work.
  static final _notOfWork = RegExp(
    '면접|접수|문의|연락|통화|전화|상담|진료|외래\\s*시간|운영|회진|셔틀|통근|행사|설명회|일시',
  );

  /// "병동 교대 간호사", "N 근무 가능자", "24시 8일", but not "3교대 근무는
  /// 아니며" or "야간 수당 별도"
  static final _byNight = _words(
    r'(?:[23]\s*교대|교대\s*(?:근무|제|간호)|(?:나이트|야간)\s*(?:근무|전담|당직|간호)|'
    r'(?<![a-z])n(?:ight)?\s*(?:-?\s*keep|근무)|'
    r'(?<!\d)24\s*시간?\s*(?:근무|교대|\d{1,2}\s*일))'
    r'(?![^\n]*(?:없|제외|안\s*함|않|아니|아님|아닌|지치|수당))',
  );

  /// "N 근무 가능자" below the hours of a day shift
  static final _nightsToo = _words('$_n\\s*근무\\s*(?:도\\s*)?가능');

  /// "야간근무는 없습니다", but not "외래: 야간근무 없음" beside a ward's hours
  static final _withoutNights = _words(
    r'(?<!(?:외래|상근|주간|검진|데이)[^\n]*)(?:나이트|야간)\s*(?:근무)?\s*[은는이가]?\s*'
    r'(?:없|안\s*함|하지\s*않)',
  );

  /// The shifts [duties] list and the lines of theirs that say more, when
  /// they are this job's: they name day, evening and night, or have the one
  /// stretch that the hours give, [given], among them.
  static (List<JobShift>, List<(String, String)>)? _listedIn(
    String duties,
    List<JobShift> given,
    int? days,
  ) {
    final reading = _Reading(duties, days: days, mayShareNames: true)..run();
    final listed = _named(reading.shifts);
    if (listed.length < 2 || listed.any((shift) => shift.name.isEmpty)) {
      return null;
    }
    final names = {for (final shift in listed) shift.name};
    final isThisJob =
        names.where(_ofWard.contains).length > 1 ||
        listed.any(
          (shift) => given.any(
            (one) => one.start == shift.start && one.end == shift.end,
          ),
        );
    if (!isThisJob) return null;
    return (
      listed,
      [
        for (final (line, rest) in reading.others)
          if (line != rest) (line, rest),
      ],
    );
  }

  /// The turns [duties] say the work takes: "병동 간호(3교대 근무)", but not
  /// "3교대에 지치신 선생님".
  static List<JobShiftPattern> _turnsIn(String duties) => {
    for (final match in _turns.allMatches(duties))
      match[1] == '3' ? JobShiftPattern.three : JobShiftPattern.two,
  }.toList();

  /// The same for what stands with the pay or the licences, where a posting
  /// for several jobs has a line for each: "병동 3교대 야간근무 6개 기준",
  /// "간호사(외래) - 상근(1명)", but not "간호조무사(병동) - 3교대(1명)".
  static List<JobShiftPattern> _patternsTyped(String text) => {
    for (final line in text.split('\n'))
      if (!_ofOthers.hasMatch(line)) ...[
        ..._turnsIn(line),
        if (line.contains('간호사') && _regular.hasMatch(line))
          JobShiftPattern.regular,
      ],
  }.toList();

  static final _ofOthers = RegExp('조무사|보호사|기사|약사|사무|보안|위생사|치료사|선사|병리사');

  /// Shifts by when they start, then the days of the week.
  static List<JobShift> _inOrder(List<JobShift> shifts) {
    int day(JobShift shift) => switch (shift.name) {
      _ when !shift.isWeekdays => -1,
      '평일' => 0,
      '주말' => 5,
      final name => '월화수목금토일'.indexOf(name[0]),
    };
    return [...shifts]..sort((a, b) {
      final byDay = day(a).compareTo(day(b));
      if (byDay != 0) return byDay;
      return day(a) < 0 ? a.start.compareTo(b.start) : 0;
    });
  }

  /// "night / off : 8개 / 10개"
  static final _nightsAndOffs = RegExp(
    '$_aNight\\s*/\\s*(?:off|오프)\\s*:?\\s*'
    r'(\d{1,2})\s*[개일]?\s*/\s*(\d{1,2})\s*[개일]?',
    caseSensitive: false,
  );

  static final _offs = [
    // "월 OFF 9개", "한달 off 8개", "월 휴무일 수 10일 이상", "OFF-9회"
    RegExp(
      r'(?:월|한\s?달|기본|평균|(?<![a-z\d/]))\s*(?:off|오프|휴무)\s*(?:일?\s?수)?'
      r'[\s:-]*(?:고정|기본|월)?\s*(\d{1,2})(?:\s*~\s*(\d{1,2}))?\s*(?:개|일|회)',
      caseSensitive: false,
    ),
    // "월 9개 OFF", "월 8일 off", "평균 9 off"
    RegExp(
      r'(?:월|한\s?달|기본|평균)\s*(\d{1,2})(?:\s*~\s*(\d{1,2}))?\s*(?:개|일|회)?'
      r'\s*(?:off|오프|휴무)',
      caseSensitive: false,
    ),
    // "3교대(N3, OFF10)"
    RegExp(
      r'(?<![a-z\d/])(?:off|오프)\s*[:-]?\s*(\d{1,2})(?:\s*~\s*(\d{1,2}))?'
      r'(?!\s*[\d:;시~.-])',
      caseSensitive: false,
    ),
  ];
  static final _offsInWords = RegExp(
    r'(?:off|오프|휴무)[^.\n]{0,14}공휴일|\d\s*[일개]\s*(?:off|오프)',
    caseSensitive: false,
  );

  static final _nights = [
    // "나이트 월 7개", "N 6개 기준", "월 나이트 3~6회", "N근무5개", "Night 4일"
    RegExp(
      '$_aNight\\s*(?:근무)?[\\s:-]*(?:기본|월)?\\s*'
      r'(\d{1,2})(?:\s*~\s*(\d{1,2}))?\s*(?:개|회|번|일)'
      r'(?!\s*(?:부터|당|~|이상|근무|연속|후|휴))',
      caseSensitive: false,
    ),
    // "N-7, E-7 기준", "3교대(N : 7)", "나이트6 포함"
    RegExp(
      '$_aNight\\s?[:-]?\\s?'
      r'(\d)(?:\s*~\s*(\d))?'
      r'(?!\s*(?:[\d:;시~.h-]|교대|조|명|인|개월|년|분|주|월|[만천원]|병동|층|차))',
      caseSensitive: false,
    ),
  ];
  static const _aNight = r'(?:나이트|야간|(?<![a-z])n(?:ight)?(?![a-z]))';

  /// The count [text] gives, or null when it gives none or more than one, and
  /// whether it gives any at all.
  static (String?, bool) _countIn(
    String text,
    List<RegExp> patterns, {
    required int min,
    required int max,
  }) {
    final counts = <String>{};
    var tells = false;
    for (final pattern in patterns) {
      for (final match in pattern.allMatches(text)) {
        final from = int.parse(match[1]!);
        final to = int.tryParse(match[2] ?? '') ?? from;
        // "나이트 1개당 9만원" counts nothing.
        tells = tells || from > 1;
        if (from < min || to > max || to < from) continue;
        counts.add(from == to ? '$from' : '$from~$to');
      }
    }
    return (counts.length == 1 ? counts.single : null, tells);
  }

  static String _without(List<RegExp> patterns, String text) =>
      patterns.fold(text, (rest, pattern) => rest.replaceAll(pattern, ''));

  /// The work [text] says the job is, such as "3교대, N전담", and whether it
  /// keeps to one shift.
  static (List<JobShiftPattern>, bool) _patternsIn(String raw) {
    // "간호사 및 야간전담 방사선사 채용" is about another job's nights.
    final text = raw.replaceAll(
      RegExp(r'(?:야간|나이트)\s*전담\s*(?=방사선사|임상병리사|물리치료사|약사)'),
      '',
    );
    final found = <(int, JobShiftPattern)>[];
    var dedicated = false;
    bool has(JobShiftPattern pattern) =>
        found.any((entry) => entry.$2 == pattern);
    void look(RegExp pattern, JobShiftPattern value) {
      final match = pattern.firstMatch(text);
      if (match == null || has(value)) return;
      found.add((match.start, value));
      dedicated = dedicated || _keeps.hasMatch(match[0]!);
    }

    look(_three, JobShiftPattern.three);
    look(_two, JobShiftPattern.two);
    if (!_threeInRow.hasMatch(text)) {
      look(_dayEvening, JobShiftPattern.dayEvening);
      look(_eveningNight, JobShiftPattern.eveningNight);
    }
    look(_dayNight, JobShiftPattern.dayNight);
    if (!has(JobShiftPattern.dayNight) && !has(JobShiftPattern.eveningNight)) {
      look(_nightOnly, JobShiftPattern.night);
    }
    if (!has(JobShiftPattern.dayEvening)) {
      look(_dayOnly, JobShiftPattern.day);
    }
    look(_eveningOnly, JobShiftPattern.evening);
    if (found.isEmpty ||
        found.length == 1 && has(JobShiftPattern.night) && !dedicated) {
      look(_rotating, JobShiftPattern.rotating);
    }
    // "단시간(6H), 상근 08:30~17:30" is part of those hours.
    if (!_partTime.hasMatch(text)) look(_regular, JobShiftPattern.regular);
    // "병동 3교대/병동 주간근무/나이트 전담" are three jobs, "주간 상근직" is one,
    // and days beside nights are not all of the work.
    final isOneOfSeveral =
        has(JobShiftPattern.three) ||
        has(JobShiftPattern.two) ||
        has(JobShiftPattern.night) && dedicated;
    final hasDays =
        has(JobShiftPattern.regular) ||
        has(JobShiftPattern.day) ||
        has(JobShiftPattern.dayEvening) ||
        has(JobShiftPattern.dayNight);
    if (isOneOfSeveral ? !hasDays : found.isEmpty && !_atNight.hasMatch(text)) {
      look(_daytime, JobShiftPattern.daytime);
    }

    found.sort((a, b) => a.$1.compareTo(b.$1));
    return ([for (final (_, pattern) in found) pattern], dedicated);
  }

  /// Whether [title], which has a job that keeps to one shift, has one for
  /// other nurses as well.
  static bool _hiresOthers(String title) => title
      .split(RegExp(r'[,+/]|및|(?<=사)[와과]\s'))
      .any((job) => job.contains('간호사') && !_keeps.hasMatch(job));

  static const _keep = r'(?:keep|킵|전담(?!\s*인력|제))';
  static const _and = r'\s*(?:[/,&·-]|및)?\s*';
  static const _d = r'(?:(?<![a-z])(?<!mid[\s-]?)d(?:ay)?|(?<!미드\s?)데이)';
  static const _e = '(?:(?<![a-z])e(?:ve(?:ning)?)?|이브닝?)';
  static const _n = '(?:(?<![a-z])n(?:ight)?|나이트|야간)';

  /// "나이트 전담", "N-keep", and "나이트 간호사", who works nights too.
  static const _own = '(?:\\s*-?\\s*$_keep|\\s*(?:근무\\s*)?간호)';

  static RegExp _words(String pattern) => RegExp(pattern, caseSensitive: false);

  static final _keeps = _words('$_keep|nk');
  static final _threeInRow = _words('$_d$_and$_e$_and$_n(?!$_own)(?![a-z])');
  static final _three = _words('3\\s*교대|${_threeInRow.pattern}');
  static final _two = _words(r'(?<![\d조])2\s*교대');
  static final _dayEvening = _words(
    '(?:(?<![a-z])d${_and}e(?![a-z])|데이$_and이브닝?|$_d$_and$_e(?![a-z]))',
  );
  static final _eveningNight = _words(
    '$_e\\s*(?:[/,&·]|및)\\s*$_n(?!$_own)(?!\\s*수당)(?![a-z])',
  );
  static final _dayNight = _words(r'주간?\s*(?:[,·/]|또는|및)\s*야간');
  static final _nightOnly = _words('$_n$_own|(?<![a-z])nk(?![a-z가-힣])');
  static final _dayOnly = _words('$_d$_own');

  /// The 이브닝 of "데이/이브닝 전담" belongs to the pair.
  static final _eveningOnly = _words(
    '(?<!(?:(?<![a-z])d|데이)\\s?[/,&·-]?\\s?)$_e$_own',
  );
  static final _rotating = _words(r'교대(?!\s*가능)');
  static final _daytime = _words(r'주간\s*(?:근무|전담)');
  static final _atNight = _words(r'(?:야간|나이트)(?!\s*(?:근무)?\s*(?:없|x))');
  static final _regular = _words(
    r'상근|통상\s*근무|(?<!반)일근|주근제|상주(?=\s*(?:근무|직|:))',
  );
  static final _partTime = _words(r'단시간|(?<!로)시간제(?!공)|파트\s?타임');
  static final _turns = _words(
    r'([23])\s*교대(?:제|\s*근무)?(?=\s*(?:\n|$|[,.()/:·-]|가능|야간|기준))',
  );

  /// What the hours themselves say, when they are named after shifts.
  /// [keepsApart] when some of them are for people who keep to one.
  static List<JobShiftPattern> _patternsOf(
    List<JobShift> shifts, {
    required bool keepsApart,
  }) {
    final names = {for (final shift in shifts) shift.name};
    final day = names.contains('데이') || names.contains('주간');
    final evening = names.contains('이브닝');
    final night = names.contains('나이트') || names.contains('야간');
    final pattern = switch ((day, evening, night)) {
      (true, true, true) =>
        keepsApart ? JobShiftPattern.allShifts : JobShiftPattern.three,
      (true, true, false) => JobShiftPattern.dayEvening,
      (false, true, true) => JobShiftPattern.eveningNight,
      (true, false, true) => JobShiftPattern.dayNight,
      _ when names.length > 1 => null,
      (false, true, false) => JobShiftPattern.evening,
      (false, false, true) => JobShiftPattern.night,
      _ when names.contains('데이') => JobShiftPattern.day,
      _ => null,
    };
    if (pattern == null) return const [];
    return [
      pattern,
      // "3교대: D …, E …, N … 상근직: 월~금 …"
      if (shifts.any((shift) => shift.isWeekdays || shift.name == '상근'))
        JobShiftPattern.regular,
    ];
  }

  /// "07:00~15:00 / 14:00~22:00 / 21:30~08:00" needs no names to be read as
  /// day, evening and night, and neither does the third when two have theirs.
  static List<JobShift> _named(List<JobShift> shifts) {
    if (shifts.length == 1) {
      // A lone set of hours needs no code to tell it from others.
      final shift = shifts.single;
      final says =
          shift.isWeekdays ||
          const {'데이', '이브닝', '나이트', 'EN', '주간', '야간'}.contains(shift.name);
      return says ? shifts : [JobShift('', shift.start, shift.end)];
    }
    final named = [
      for (final shift in shifts)
        if (shift.name.isNotEmpty) shift,
    ];
    if (named.length == shifts.length) {
      final isWard = shifts.any((shift) => shift.name == '이브닝');
      return [
        for (final shift in shifts)
          JobShift(
            switch (shift.name) {
              '주간' when isWard => '데이',
              '야간' when isWard => '나이트',
              final name => name,
            },
            shift.start,
            shift.end,
          ),
      ];
    }
    // "08:30~17:30, 토요일 08:30~12:30"
    if (shifts.length - named.length == 1 &&
        named.isNotEmpty &&
        named.every((shift) => shift.isWeekend)) {
      return [
        for (final shift in shifts)
          shift.name.isEmpty ? JobShift('평일', shift.start, shift.end) : shift,
      ];
    }
    final times = {for (final shift in shifts) shift.time};
    if (times.length == shifts.length &&
        named.every((shift) => _ofWard.contains(shift.name))) {
      // Two sets of hours are day and evening; a day and a night may be two
      // jobs, so those keep what the posting says.
      if (named.isNotEmpty ||
          shifts.length == 3 ||
          !times.contains(ShiftTime.night)) {
        return [
          for (final shift in shifts)
            JobShift(
              switch (shift.time) {
                ShiftTime.day => '데이',
                ShiftTime.evening => '이브닝',
                ShiftTime.night => '나이트',
              },
              shift.start,
              shift.end,
            ),
        ];
      }
    }
    // Hours with names beside hours without them cannot be told apart.
    return named.isEmpty ? shifts : const [];
  }

  /// A night-only job may still list the hours of every shift; only its own
  /// are worth drawing. Null when the hours are not what the title says.
  static List<JobShift>? _only(
    List<JobShiftPattern> patterns,
    List<JobShift> shifts,
  ) {
    if (patterns.length != 1 || shifts.length < 2) return shifts;
    final keep = switch (patterns.single) {
      JobShiftPattern.night => const {'나이트', '야간'},
      JobShiftPattern.day => const {'데이', '주간'},
      JobShiftPattern.evening => const {'이브닝'},
      JobShiftPattern.dayEvening => const {'데이', '이브닝'},
      JobShiftPattern.eveningNight => const {'이브닝', '나이트'},
      _ => null,
    };
    if (keep == null) return shifts;
    final kept = [
      for (final shift in shifts)
        if (keep.contains(shift.name)) shift,
    ];
    if (kept.isNotEmpty) return kept;
    final namesShifts = shifts.any((shift) => _ofWard.contains(shift.name));
    return namesShifts ? null : shifts;
  }

  static const _wide = '：～∼〜–—−；（）＊，';
  static const _plain = ':~~~---;()*,';

  static String _normalize(String raw) {
    final buffer = StringBuffer();
    for (final unit in raw.replaceAll('\r\n', '\n').runes) {
      final char = String.fromCharCode(unit);
      final index = _wide.indexOf(char);
      if (index >= 0) {
        buffer.write(_plain[index]);
      } else if (unit >= 0xFF10 && unit <= 0xFF19) {
        buffer.writeCharCode(unit - 0xFF10 + 0x30);
      } else {
        buffer.write(char == '\r' ? '\n' : char);
      }
    }
    return buffer
        .toString()
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[^\S\n]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .join('\n')
        .trim();
  }
}

/// Reads the ranges of time in a posting's hours, telling work from breaks.
class _Reading {
  _Reading(this.text, {this.days, this.mayShareNames = false});

  final String text;

  /// Whether two sets of hours can both be a day, evening or night shift:
  /// "D 07:00~16:00, D 09:00~18:00".
  final bool mayShareNames;

  /// The days a week that the page tells already.
  final int? days;

  /// Whether every time in [text] was understood.
  bool isUnderstood = false;

  /// Empty unless the text [isUnderstood].
  List<JobShift> shifts = const [];

  /// Whether some of the hours are those of weekdays, as in "월~금
  /// 09:00~18:00", even where the rest was not understood.
  bool hasWeekdayHours = false;

  /// The lines of [text] that hold more than the hours in [shifts], and what
  /// is left of each without them. All of them unless the text
  /// [isUnderstood].
  late List<(String line, String rest)> others = [
    for (final line in text.split('\n')) (line, line),
  ];

  static const _maxShifts = 5;

  static const _partOfDay = r'(?:익일|명일|다음\s?날|오전|오후|정오|자정|새벽|아침|저녁|밤|낮|AM|PM)';

  // Bounded, or a long run of brackets takes seconds to read, and with one way
  // to read what stands between two words, or a row of them never ends.
  static const _part =
      '(?:[(\\s]{0,4}$_partOfDay'
      '(?:\\s*(?:\\)\\s*){0,4}(?::\\s*)?(?:\\(\\s*){0,4}$_partOfDay)*'
      '[)\\s]{0,4}:?\\s*)?';
  static const _clock =
      r'(\d{1,2})(?!\d)(?:\s*[:;]\s*(\d{2})(?!\d)(?:\s*분)?|'
      r'\s*시(?!간)\s*:?(?:\s*(\d{1,2})\s*분?(?!\d))?)?(?:\s*(AM|PM)\b)?';
  static final _range = RegExp(
    '($_part)(?<![\\d.]|\\d[,:;])$_clock\\s*(?:부터|~|-+>?)\\s*($_part)$_clock',
    caseSensitive: false,
  );

  /// What the page tells apart from the hours: the pattern, the days and
  /// hours a week, and that it is about nurses.
  static final _saidElsewhere = RegExp(
    r'[23]?\s*교대(?:제|\s*근무)?|상근(?:직|제)?|상시|통상\s*근무|'
    r'주간(?=\s*(?:근무|상근))|주\s*\d{2}\s*시간|간호[사부직]|병동',
  );
  static final _daysAWeek = RegExp(r'주\s*(\d)\s*일(?:제|\s*근무)?');

  /// How long a shift is: "07:00 ~ 15:00 08hr", "(8시간)"
  static final _length = RegExp(r'(?<!\d)\d{1,2}\s*(?:hrs?(?![a-z])|시간)');

  /// Any time left over once the ranges are taken out.
  static final _stray = RegExp(
    r'\d{1,2}\s*[:;]\s*\d{2}|\d{1,2}\s*시(?![간작설험행])',
  );

  static final _nextDay = RegExp('익일|다음|명일');

  /// "휴게시간 12:00", "(휴게) 12:00", but not "(휴게 1시간), E 14:00", whose
  /// break is of the shift before.
  static final _break = RegExp(
    r'(?:휴게|휴계|휴식|점심|중식|석식|식사|\(\s*휴(?![가-힣])|휴\s*(?=\d|$))'
    r'(?:[^)]*|[^)\d]*\)[\s:]*)$',
  );
  static final _breakLength = RegExp(
    r'(?:휴게|휴계|휴식|휴)\s*(?:시간)?\s*:?\s*(?:총|각)?\s*[\d.]+\s*(?:시간|분|h)',
    caseSensitive: false,
  );

  /// A line that is all breaks: "휴게시간 : D 12:00~13:00, E 17:00~18:00".
  static final _breakLine = RegExp(r'^[^가-힣A-Za-z0-9]*(?:휴게|휴계|휴식|점심)');

  /// The stretches of work in [text] with the lines they stand in, however
  /// little of the rest can be read.
  static Iterable<(String line, RegExpMatch match, JobShift shift)> stretchesIn(
    String text,
  ) sync* {
    for (final line in text.split('\n')) {
      if (_breakLine.hasMatch(line)) continue;
      var from = 0;
      for (final match in _range.allMatches(line).where(_isTime)) {
        final before = line.substring(from, match.start);
        from = match.end;
        if (_break.hasMatch(before.replaceAll(_breakLength, ''))) continue;
        final shift = _shift(match, before, '', '');
        // "08:30 ~ 17:.30" is a slip of the finger, not 17:00.
        final isCut = RegExp(r'\s*[:;]').matchAsPrefix(line, match.end) != null;
        if (shift != null && shift.minutes >= 3 * 60 && !isCut) {
          yield (line, match, shift);
        }
      }
    }
  }

  void run() {
    final found = <JobShift>[];
    // Each line, and what is left of it once its hours are taken out.
    final lines = <(String, String)>[];
    var inBreaks = false;
    var heading = '';
    for (final line in text.split('\n')) {
      final matches = _range.allMatches(line).where(_isTime).toList();
      if (matches.isEmpty) {
        // "휴게시간" alone on a line heads the breaks below it.
        if (_breakLine.hasMatch(line)) {
          inBreaks = inBreaks || !line.contains(RegExp(r'\d'));
        } else if (line.contains('근무')) {
          inBreaks = false;
        }
        heading = line;
        lines.add((line, line));
        continue;
      }
      final rest = StringBuffer();
      var from = 0;
      final allBreaks = inBreaks || _breakLine.hasMatch(line);
      var afterBreak = false;
      for (final (index, match) in matches.indexed) {
        final before = line.substring(from, match.start);
        final after = line.substring(
          match.end,
          index + 1 < matches.length ? matches[index + 1].start : line.length,
        );
        // Breaks run on ("휴게 01:00~02:00, 04:30~05:00") until their
        // brackets close or the next shift is named.
        final isBreak =
            allBreaks ||
            _break.hasMatch(before.replaceAll(_breakLength, '')) ||
            (afterBreak && !before.contains(')') && _nameIn(before) == null);
        rest.write('$before ');
        if (isBreak) {
          // Breaks are not drawn, so their line is worth reading.
          rest.write('휴게 ');
        } else {
          final shift = _shift(match, before, after, heading);
          if (shift == null) return;
          found.add(shift);
          hasWeekdayHours =
              hasWeekdayHours || shift.isWeekdays && !shift.isWeekend;
        }
        afterBreak = isBreak;
        from = match.end;
      }
      rest.write(line.substring(from));
      lines.add((line, rest.toString()));
      heading = '';
    }

    if (lines.any((line) => _stray.hasMatch(line.$2))) return;
    final distinct = _distinct(found);
    if (distinct == null) return;
    isUnderstood = true;
    shifts = distinct;
    others = [
      for (final line in lines)
        if (saysMore(line.$2, days: days, isDrawn: found.isNotEmpty)) line,
    ];
  }

  /// Whether [rest], a line without its hours, still tells something, when
  /// the page has the [days] a week. How long a shift is and which days have
  /// it show only where the shifts are drawn.
  static bool saysMore(String rest, {required bool isDrawn, int? days}) {
    var left = rest
        .replaceAll(_saidElsewhere, '')
        .replaceAllMapped(
          _daysAWeek,
          (match) => match[1] == '$days' ? '' : match[0]!,
        );
    if (isDrawn) left = left.replaceAll(_length, '');
    return left
        .replaceAllMapped(_namePattern, (match) {
          final weekdays = (match as RegExpMatch).namedGroup('weekdays');
          return isDrawn ? '' : weekdays ?? '';
        })
        .replaceAll(
          RegExp(r'\(?근[무로]\s*시간\)?(?:은|는)?|근무자?|형태|상세|평일|기준|기본|고정|및'),
          '',
        )
        .contains(RegExp(r'[가-힣A-Za-z0-9]'));
  }

  /// "1-2회" and "8~9일" look like ranges; times have minutes or 시 on at
  /// least one side.
  static bool _isTime(RegExpMatch match) {
    final written = match[0]!;
    if (!written.contains(RegExp(r'[:;시]|AM|PM', caseSensitive: false))) {
      return false;
    }
    return int.parse(match[2]!) <= 24 && int.parse(match[7]!) <= 24;
  }

  static JobShift? _shift(
    RegExpMatch match,
    String before,
    String after,
    String heading,
  ) {
    final start = _minutes(
      match[1]!,
      match[2]!,
      match[3] ?? match[4],
      match[5],
    );
    var end = _minutes(match[6]!, match[7]!, match[8] ?? match[9], match[10]);
    if (start == null || end == null) return null;
    while (end! <= start) {
      end += _dayMinutes;
    }
    final name = _nameIn(before) ?? _nameAtStart(after) ?? _nameIn(heading);
    // "오후 2:30 - 10:30" means 10:30 at night, and "9시~1시" one o'clock.
    final endHasPart = _partOf(match[6]!, match[10]) != null;
    final startHasPart = _partOf(match[1]!, match[5]) != null;
    final isMorning = start >= 5 * 60 && start < 12 * 60;
    final isNextDay = match[6]!.contains(_nextDay) || name == 'EN';
    if (!endHasPart &&
        !isNextDay &&
        end - start >
            (startHasPart
                    ? 14
                    : isMorning
                    ? 12
                    : 16) *
                60) {
      final sooner = end - 12 * 60;
      if (sooner - start >= 3 * 60) end = sooner;
    }
    // A stretch longer than a night on call is a typo, unless it says 익일.
    if (end - start > JobShift._nightOnCall && !isNextDay) {
      return null;
    }
    final unnamed = JobShift('', start, end);
    // The E of "D 06:00~13:00, E 09:00~16:00" is no evening.
    if (name == '이브닝' && _codeE.hasMatch(before) && end <= 16 * 60) {
      return JobShift('E', start, end);
    }
    // "(N근무 5개)" above the hours of a day shift is not that shift's name.
    final fits = switch (name) {
      '데이' => unnamed.time != ShiftTime.night,
      '이브닝' => unnamed.time != ShiftTime.day || start >= 9 * 60,
      '나이트' || 'EN' => unnamed.time == ShiftTime.night,
      _ => true,
    };
    return name == null || !fits ? unnamed : JobShift(name, start, end);
  }

  static final _codeE = RegExp(r'(?<![a-z])e[\s:(-]*$', caseSensitive: false);

  static String? _partOf(String prefix, String? suffix) => RegExp(
    r'오전|오후|정오|자정|새벽|아침|저녁|밤|낮|AM|PM',
    caseSensitive: false,
  ).firstMatch('$prefix${suffix ?? ''}')?[0]?.toUpperCase();

  static int? _minutes(
    String prefix,
    String hourText,
    String? minuteText,
    String? suffix,
  ) {
    var hour = int.parse(hourText);
    final minute = int.parse(minuteText ?? '0');
    if (minute > 59) return null;
    switch (_partOf(prefix, suffix)) {
      case '오후' || '저녁' || 'PM' || '낮':
        if (hour < 12) hour += 12;
      case '밤':
        if (hour == 12) {
          hour = 0;
        } else if (hour >= 6 && hour < 12) {
          hour += 12;
        }
      case '오전' || '새벽' || '아침' || 'AM':
        if (hour == 12) hour = 0;
      case '자정':
        hour = 0;
    }
    return (hour % 24) * 60 + minute;
  }

  /// The shifts without repeats, or null when the same name has different
  /// hours in different wards, or there are too many to draw.
  List<JobShift>? _distinct(List<JobShift> found) {
    final kept = <JobShift>[];
    for (final shift in found) {
      // An hour or two inside a shift is a break nobody named.
      final isInside = found.any(
        (other) =>
            other.minutes >= 240 &&
            _overlaps(other, shift.start) &&
            shift.minutes <= 150,
      );
      if (isInside || kept.contains(shift)) continue;
      if (shift.minutes < 60 ||
          !(mayShareNames && _ofWard.contains(shift.name)) &&
              shift.name.isNotEmpty &&
              kept.any((other) => other.name == shift.name)) {
        return null;
      }
      kept.add(shift);
    }
    return kept.length > _maxShifts ? null : kept;
  }

  static bool _overlaps(JobShift shift, int minute) =>
      minute >= shift.start && minute < shift.end ||
      minute + _dayMinutes >= shift.start && minute + _dayMinutes < shift.end;

  static const _weekday = '[월화수목금토일]';
  static final _namePattern = RegExp(
    '(?<weekdays>$_weekday요일\\s?부터\\s?$_weekday요일|'
    '(?<![가-힣\\d])$_weekday(?:요일)?(?:\\s?[~,/·-]\\s?$_weekday(?:요일)?)+|'
    '월수금|화목토|월화목금|수토|$_weekday요일|평일|주말|'
    '(?<![가-힣\\d])$_weekday(?=[\\s:()]*\$))|'
    '(?<midday>미드\\s?데이|(?<![a-z])mid\\s?-?day)|'
    '(?<both>이브(?:닝)?나이트)|'
    '(?<day>데\\s*이(?!케어)|(?<![a-z])day(?![a-z])|낮번|낮)|'
    '(?<evening>이\\s?브\\s?닝?|(?<![a-z])eve(?:n?ing)?(?![a-z])|(?<![a-z])enening|초번|저녁|오후\\s?근무)|'
    '(?<night>나이트|(?<![a-z])(?:night|ngt)(?![a-z])|밤번|밤|심야)|'
    '(?<plain>주간|야간|상근|상주|종일|반일|오전조|오후조|[ab1-4]조)|'
    '(?<![a-z0-9])(?<code>9a|en|md|ss|d\\d|[densmfjpba])(?![a-z])',
    caseSensitive: false,
  );

  static String? _nameIn(String text) {
    final matches = _namePattern.allMatches(text).toList();
    if (matches.isEmpty) return null;
    // "D/E 근무" names two shifts at once, so neither.
    if (matches.length > 1) {
      final before = matches[matches.length - 2];
      final gap = text.substring(before.end, matches.last.start);
      if (RegExp(r'^\s*[/,&·]\s*$').hasMatch(gap)) return null;
    }
    return _nameOf(matches.last);
  }

  /// A name after the hours: "07:00~16:00 (데이)", "7시 ~ 4시 / 데이".
  static String? _nameAtStart(String text) {
    final match = _namePattern.firstMatch(text);
    if (match == null) return null;
    final gap = text.substring(0, match.start);
    return RegExp(r'^[\s()/·:-]*$').hasMatch(gap) ? _nameOf(match) : null;
  }

  static String _nameOf(RegExpMatch match) {
    if (match.namedGroup('weekdays') case final weekdays?) {
      return _weekdayName(weekdays);
    }
    if (match.namedGroup('midday') != null) return '미드데이';
    if (match.namedGroup('both') != null) return 'EN';
    if (match.namedGroup('day') != null) return '데이';
    if (match.namedGroup('evening') != null) return '이브닝';
    if (match.namedGroup('night') != null) return '나이트';
    if (match.namedGroup('plain') case final plain?) return plain.toUpperCase();
    return switch (match.namedGroup('code')!.toUpperCase()) {
      'D' => '데이',
      'E' => '이브닝',
      'N' => '나이트',
      final code => code,
    };
  }

  static String _weekdayName(String written) {
    if (written.length == 1) return '$written요일';
    if (written.length == 3 && written.endsWith('요일')) return written;
    if (written == '평일' || written == '주말') return written;
    final days = [
      for (final match in RegExp(
        _weekday,
      ).allMatches(written.replaceAll('요일', '')))
        match[0]!,
    ];
    final spans = written.contains(RegExp('[~-]|부터')) && days.length == 2;
    return days.join(spans ? '–' : '·');
  }
}
