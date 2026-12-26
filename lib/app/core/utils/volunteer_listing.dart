import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:flutter/foundation.dart';

/// Whether a program runs when someone is free.
enum VolunteerFit { yes, unsure, no }

/// What a list tells of a volunteer program before it is opened: when it
/// runs, what one does there, who can join and until when.
class VolunteerListing {
  VolunteerListing._(this.program);

  final VolunteerProgram program;

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static DateTime get today => kstToday(now: clock());

  /// How long until [day] is over in Korea, and a moment more.
  static Duration untilOver(DateTime day) => day
      .add(const Duration(days: 1, seconds: 1))
      .difference(clock().toUtc().seoulWallTime);

  static final _cache = Expando<VolunteerListing>();

  static VolunteerListing of(VolunteerProgram program) =>
      _cache[program] ??= VolunteerListing._(program);

  /// Known only as an event in the app, whose card makes up for what the
  /// event does not say: its last day is then the first, its deadline either
  /// of the two, and its hour the morning.
  late final bool isEventOnly =
      program.sources.isNotEmpty &&
      program.sources.every((source) => source == VolunteerSource.duit);

  /// Whether the card stands for several sessions, each with days, a place
  /// and a deadline of its own.
  bool get hasSessions => program.openSessionCount > 1;

  // ---------- When ----------

  bool get _tellsPeriod =>
      !isEventOnly || program.activityStartDate != program.activityEndDate;

  /// The first and the last day of it. Null when nobody can tell.
  late final DateTime? startDay = _tellsPeriod
      ? program.activityStartDate
      : null;
  late final DateTime? endDay = _tellsPeriod ? program.activityEndDate : null;

  /// The day it takes place, if that is a single one.
  late final DateTime? onlyDay = startDay == endDay ? startDay : null;

  /// The days of the week it runs on. Empty when nobody can tell.
  late final Set<Weekday> weekdays = switch (onlyDay) {
    final day? => {Weekday.of(day)},
    null when _knowsDays => {...program.weekdays},
    null => {?_dayInTitle},
  };

  /// The parts of the day it runs in. Empty when nobody can tell.
  late final Set<VolunteerTimeSlot> timeSlots = _knowsHours
      ? {...program.timeSlots}
      : {?_slotInTitle};

  /// Whether its days and hours are on record. Where they are not, its title
  /// may name them: "금요일 오후 외래 봉사". That rules out the other days, but
  /// is not enough to promise this one.
  bool get _knowsDays =>
      onlyDay != null || (_tellsPeriod && program.weekdays.isNotEmpty);
  bool get _knowsHours =>
      program.timeSlots.isNotEmpty &&
      !(isEventOnly && program.timeSlots.contains(VolunteerTimeSlot.morning));

  /// The words of a card with several sessions are those of one of them.
  Weekday? get _dayInTitle {
    if (hasSessions || _otherDays.hasMatch(program.title)) return null;
    final names = _dayName.allMatches(program.title).toList();
    return names.length == 1
        ? Weekday.values.firstWhere((day) => day.shortName == names.single[1])
        : null;
  }

  VolunteerTimeSlot? get _slotInTitle {
    if (hasSessions || _otherHours.hasMatch(program.title)) return null;
    final named = _slotsIn(program.title);
    return named.length == 1 ? named.single : null;
  }

  static final _dayName = RegExp('(?<![월화수목금토일])([월화수목금토일])요일');

  /// Of when one applies, or when it does not take place: "금요일 오후 6시까지
  /// 접수", "월요일은 휴관".
  static const _notOfIt = '까지|부터|마감|휴[관무진일원]|제외|불가';

  /// "화, 금요일", "평일·토요일".
  static final _otherDays = RegExp(
    '$_notOfIt|평일|주중|주말|매일|'
    r'[월화수목금토일]\s*[~\-–,·/]\s*[월화수목금토일]요일',
  );

  /// "저녁 식사 돕기" is before the evening, and "오후 7시" is in it.
  static final _otherHours = RegExp(
    '$_notOfIt|'
    r'저녁\s*(?:식|도시락|밥|급식|배식)|오후\s*(?:[6-9]|1[01])(?!\d)',
  );

  static Set<VolunteerTimeSlot> _slotsIn(String text) => {
    for (final slot in VolunteerTimeSlot.values)
      if (text.contains(slot.displayName)) slot,
  };

  /// Whether one can go on [day], a calendar day held at midnight UTC.
  VolunteerFit fitOn(DateTime day) {
    final end = endDay;
    if (day.isBefore(_nextDay) || (end != null && day.isAfter(end))) {
      return VolunteerFit.no;
    }
    if (weekdays.isEmpty) return VolunteerFit.unsure;
    if (!weekdays.contains(Weekday.of(day))) return VolunteerFit.no;
    return startDay != null && end != null && _knowsDays
        ? VolunteerFit.yes
        : VolunteerFit.unsure;
  }

  /// The first day one could go: the one it starts on or takes applications
  /// from, today, or tomorrow once its hours of today are over.
  DateTime get _nextDay {
    final isOverToday =
        timeSlots.isNotEmpty && !timeSlots.any((slot) => _isAhead(slot, today));
    return [
      isOverToday ? today.add(const Duration(days: 1)) : today,
      ?startDay,
      if (program.status == VolunteerStatus.upcoming) ?program.recruitStartDate,
    ].reduce((a, b) => a.isAfter(b) ? a : b);
  }

  /// Whether [slot] of [day] is not over yet.
  static bool _isAhead(VolunteerTimeSlot slot, DateTime day) =>
      day != today || clock().toUtc().seoulWallTime.hour < slot.endsAt;

  /// Whether nothing is left of [free], as of this morning in the afternoon.
  static bool isOver(VolunteerFreeTime free) =>
      free.asksTime &&
      free.days.isNotEmpty &&
      !free.days.any(
        (day) => free.timeSlots.any((slot) => _isAhead(slot, day)),
      );

  /// Whether it runs when someone is free.
  VolunteerFit fit(VolunteerFreeTime free) {
    if (!free.asksAnything) return VolunteerFit.yes;
    final days = _daysFor(free);
    if (days.isEmpty) return VolunteerFit.no;
    final isSureOfDays =
        !free.asksDays ||
        (free.days.isEmpty
            ? _knowsDays
            : days.any((day) => fitOn(day) == VolunteerFit.yes));
    final isSureOfHours = !free.asksTime || _knowsHours;
    return isSureOfDays && isSureOfHours && _goTogether(days, free)
        ? VolunteerFit.yes
        : VolunteerFit.unsure;
  }

  /// The days to come that someone is free and that it may run on, at hours
  /// they have.
  List<DateTime> _daysFor(VolunteerFreeTime free) {
    final first = _nextDay;
    final asked = free.days.isNotEmpty
        ? free.days
        : [
            // The first may be over by the hours asked for, and comes again.
            for (var ahead = 0; ahead <= Weekday.values.length; ahead++)
              if (first.add(Duration(days: ahead)) case final day
                  when !free.asksDays ||
                      free.weekdays.contains(Weekday.of(day)))
                day,
          ];
    bool mayBeAtTheirHours(DateTime day) {
      final hours = free.timeSlots.where((slot) => _isAhead(slot, day));
      return hours.isNotEmpty &&
          (timeSlots.isEmpty || hours.any(timeSlots.contains));
    }

    return [
      for (final day in asked)
        if (fitOn(day) != VolunteerFit.no &&
            (!free.asksTime || mayBeAtTheirHours(day)))
          day,
    ];
  }

  /// Several sessions share one card, which does not tell whose days go with
  /// which hours. One on Saturday mornings and one on Monday afternoons make
  /// none on a Saturday afternoon.
  bool _goTogether(List<DateTime> days, VolunteerFreeTime free) =>
      !hasSessions ||
      !free.asksDays ||
      !free.asksTime ||
      free.timeSlots.containsAll(timeSlots) ||
      days.map(Weekday.of).toSet().containsAll(weekdays);

  /// The days of the week it runs on that someone is free.
  Set<Weekday> matching(VolunteerFreeTime free) => free.asksDays
      ? weekdays.intersection(_daysFor(free).map(Weekday.of).toSet())
      : const {};

  /// Whether any of its days is still to come: one on Saturdays that ends on
  /// a Thursday has none in its last week.
  bool get _hasDaysLeft {
    final first = _nextDay;
    final end = endDay;
    return [
      for (var ahead = 0; ahead < Weekday.values.length; ahead++)
        first.add(Duration(days: ahead)),
    ].any(
      (day) =>
          (end == null || !day.isAfter(end)) &&
          (!_knowsDays || weekdays.contains(Weekday.of(day))),
    );
  }

  /// Its days as they are read out: `평일 오전`, `월요일부터 목요일까지`,
  /// `1월 9일 토요일 오후`, `오후, 요일 확인 필요`.
  String get spokenRhythm {
    final days = [
      for (final day in Weekday.values)
        if (weekdays.contains(day)) '${day.shortName}요일',
    ];
    final name = VolunteerText.days(weekdays);
    final known = [
      if (onlyDay case final day?)
        '${dateOf(day)} ${days.single}'
      else if (name != null)
        if (name.contains('~'))
          '${days.first}부터 ${days.last}까지'
        else if (name.length > 1 && !name.contains('·'))
          name
        else
          days.join(' '),
      ?VolunteerText.times(timeSlots),
    ].join(' ');
    return [
      if (known.isNotEmpty) known,
      if (days.isEmpty && !isClosed) '요일 확인 필요',
    ].join(', ');
  }

  // ---------- What ----------

  /// What one does there, in a line written by AI, or else the posting's own
  /// title.
  late final String intro = switch (program.summary) {
    final summary? => _withoutLoneSlot(_plain(summary)),
    null => title,
  };

  /// What the posting calls itself, without the organization in front.
  late final String title = _withoutLoneSlot(
    WidgetText.eventTitle(program.title, program.organization.name),
  );

  late final String organization = WidgetText.organization(
    program.organization.name.replaceFirst(_halfLegalForm, ''),
  );

  /// "의)한빛의료재단".
  static final _halfLegalForm = RegExp(r'^(?:주|유|재|사|의|학|복|사복)\)\s*');

  /// Every line is about volunteering, so none has to end in saying so:
  /// "안내를 돕는 봉사예요" is "안내를 도와요".
  static String _plain(String summary) {
    final line = summary.trim().replaceFirst(_fullStop, '');
    for (final MapEntry(key: long, value: short) in _shorter.entries) {
      if (line.endsWith(long)) {
        return line.substring(0, line.length - long.length) + short;
      }
    }
    return line;
  }

  static final _fullStop = RegExp(r'[.!\s]+$');
  static const _shorter = {
    '하는 봉사예요': '해요',
    '돕는 봉사예요': '도와요',
    '드리는 봉사예요': '드려요',
  };

  /// A posting for each half of the day has one card, whose words are those
  /// of one of them.
  String _withoutLoneSlot(String text) {
    final named = _slotsIn(text);
    if (!hasSessions || named.length != 1 || setEquals(timeSlots, named)) {
      return text;
    }
    final plain = text
        .replaceAll(_slotAside, '')
        .replaceAll(_slot, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return plain.isEmpty ? text : plain;
  }

  static final _slotAside = RegExp(
    r'\s*(?:[(\[]\s*(?:오전|오후|저녁)\s*[)\]]|[-–:/]\s*(?:오전|오후|저녁)$)',
  );

  /// Not of a time of day, "오후 1시~5시", nor one of several words in an
  /// aside, "(오전 / 주 1회)".
  static final _slot = RegExp(
    r'(?<![(\[]\s*)(?:오전|오후|저녁)(?:에|반|조)?(?=\s|$)(?!\s*[\d/~\-–:,·&+])',
  );

  // ---------- Facts ----------

  String? get place => VolunteerText.location(program);

  /// Whether one takes part from anywhere. One of the portals has it only in
  /// the title, or for a place. "대면·비대면 수업" leaves it open.
  late final bool isRemote =
      program.isOnline ||
      (program.title.contains(VolunteerTag.online.displayName) ||
              _anywhere.hasMatch(program.place ?? '')) &&
          !_inPerson.hasMatch('${program.title} ${program.place}');
  static final _anywhere = RegExp('^(?:비대면|온라인|재택)');
  static final _inPerson = RegExp('(?<!비)대면|오프라인');

  /// "단체 키트봉사", which has a posting of its own for those who come alone.
  static final _forGroups = RegExp(r'단체\s*(?:키트)?봉사(?!는|자|단)');

  /// Who can join, where that is not everyone.
  late final List<ListingLabel> conditions = [
    if (_forGroups.hasMatch(program.title)) ('단체 봉사', ListingTone.plain),
    // A license of any kind, not only a nurse's. Where students are asked for
    // too, it takes one or the other.
    if (_has(VolunteerTag.licenseRequired))
      (
        _has(VolunteerTag.studentWelcome) ? '자격 조건 있음' : '면허 필요',
        ListingTone.plain,
      ),
    if (_has(VolunteerTag.studentOnly)) ('학생만', ListingTone.plain),
    if (_has(VolunteerTag.nursePreferred)) ('간호사 우대', ListingTone.open),
    if (_has(VolunteerTag.studentWelcome) &&
        !_has(VolunteerTag.licenseRequired))
      ('학생 환영', ListingTone.open),
  ];

  bool _has(VolunteerTag tag) => program.tags.contains(tag);

  /// Beyond this it is not news that a program goes on.
  static const _soon = 28;

  /// When it starts, or that it ends soon: `1월 4일부터 활동`,
  /// `1월 4일~31일 활동`, `12월 31일까지 활동`. Null while it just goes on, and
  /// when nobody can tell.
  ListingLabel? get activity {
    if (!_hasDaysLeft) return ('남은 활동일 없음', ListingTone.unsure);
    if (onlyDay != null) return null;
    final start = startDay;
    final end = endDay;
    if (start != null && start.isAfter(today)) {
      final isShort = end != null && end.difference(start).inDays <= _soon + 2;
      return (
        isShort
            ? '${dateOf(start)}~${end.month == start.month ? '' : '${end.month}월 '}${end.day}일 활동'
            : '${dateOf(start)}부터 활동',
        ListingTone.plain,
      );
    }
    return end != null && end.difference(today).inDays <= _soon
        ? ('${dateOf(end)}까지 활동', ListingTone.plain)
        : null;
  }

  /// The last day to apply. Null when nobody can tell.
  late final DateTime? lastDayToApply =
      isEventOnly &&
          (program.recruitEndDate == program.activityStartDate ||
              program.recruitEndDate == program.activityEndDate)
      ? null
      : program.recruitEndDate;

  /// Until when one can apply: `오늘 마감`, `빠르면 1월 5일 마감`,
  /// `1월 9일 모집 시작`.
  ListingLabel get deadline {
    if (_saysClosed) return _closed;
    switch (program.status) {
      case VolunteerStatus.closed:
        return _closed;
      case VolunteerStatus.upcoming:
        final start = program.recruitStartDate;
        return (
          start == null ? '모집 예정' : '${dateOf(start)} 모집 시작',
          ListingTone.plain,
        );
      case VolunteerStatus.open || VolunteerStatus.unknown:
    }
    final end = lastDayToApply;
    if (end == null) {
      return isEventOnly
          ? ('마감일 확인 필요', ListingTone.unsure)
          : ('마감일 미등록', ListingTone.missing);
    }
    final days = end.difference(today).inDays;
    if (days < 0) return _closed;
    final when = switch (days) {
      0 => '오늘',
      1 => '내일',
      < 10 => '$days일 뒤',
      _ => dateOf(end),
    };
    return (
      hasSessions ? '빠르면 $when 마감' : '$when 마감',
      days <= 3 ? ListingTone.urgent : ListingTone.plain,
    );
  }

  static const ListingLabel _closed = ('모집 마감', ListingTone.missing);

  bool get isClosed => deadline == _closed;

  /// "[모집완료] 급식 보조", which its portal still has as open.
  bool get _saysClosed => !hasSessions && _isOver.hasMatch(program.title);
  static final _isOver = RegExp(
    r'모집\s*(?:완료|종료)(?!\s*(?:일|시|까지|예정))|'
    r'[\[(]\s*(?:모집\s*)?마감\s*[\])]',
  );

  /// `회차 3개`.
  ListingLabel? get sessions => hasSessions
      ? ('회차 ${program.openSessionCount}개', ListingTone.plain)
      : null;

  /// That as many have applied as it takes. Some still take more, so it only
  /// gives the numbers.
  ListingLabel? get turnout {
    final VolunteerProgram(:recruitCount, :appliedCount) = program;
    if (hasSessions ||
        recruitCount == null ||
        recruitCount <= 0 ||
        appliedCount == null ||
        appliedCount < recruitCount) {
      return null;
    }
    return ('$recruitCount명 모집에 $appliedCount명 신청', ListingTone.unsure);
  }

  /// What only the posting of an event tells: also whether the time counts as
  /// volunteering, which the portals see to for every other program.
  ListingLabel? get _elsewhere {
    if (!isEventOnly) return null;
    final missing = [
      if (!_tellsPeriod) '활동 기간',
      if (_lacksDeadline) '마감일',
      '봉사시간',
    ].join('·');
    return ('$missing은 공고에서 확인', ListingTone.unsure);
  }

  bool get _lacksDeadline =>
      program.status != VolunteerStatus.upcoming && lastDayToApply == null;

  List<ListingLabel> get facts => [
    if (place case final place?) (place, ListingTone.plain),
    if (isRemote && !program.isOnline)
      (VolunteerTag.online.displayName, ListingTone.plain),
    if (isClosed)
      _closed
    else ...[
      ...conditions,
      ?activity,
      if (!isEventOnly || !_lacksDeadline) deadline,
      ?sessions,
      ?turnout,
      ?_elsewhere,
    ],
  ];

  /// `1월 9일`, with the year where it could be mistaken for the one before.
  static String dateOf(DateTime day) {
    final text = '${day.month}월 ${day.day}일';
    return day.difference(today).inDays.abs() > 330
        ? '${day.year}년 $text'
        : text;
  }
}
