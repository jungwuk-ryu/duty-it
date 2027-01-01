import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// Something in the phone's calendar that may be a duty: what it is called and
/// when it is. Nothing else about it is looked at.
class CalendarNote {
  const CalendarNote({
    this.id = '',
    required this.title,
    required this.firstDay,
    required this.lastDay,
    this.calendar = '',
    this.isLong = true,
  });

  /// Tells it from the others.
  final String id;

  final String title;

  /// Days on the calendar, without a time.
  final DateTime firstDay;
  final DateTime lastDay;

  /// Which of the phone's calendars it is in.
  final String calendar;

  /// Whether it takes the whole day, or as long as a shift does.
  final bool isLong;
}

/// A title that stands for a duty, and the days it is on.
class NotedDuty {
  NotedDuty._(this.title, this.meaning, {required this._isShift});

  /// Without what is only said around the duty, such as its hours.
  final String title;

  /// The duty it names. Null for a title nobody knows.
  final CaptureMeaning? meaning;
  final days = <DateTime>{};

  /// Whether somebody works then. The others are days off, leaves and
  /// trainings.
  final bool _isShift;

  /// How often it was written down in each month: once for several days in a
  /// row.
  final _times = <DateTime, int>{};
  bool _isLong = true;

  bool get _isFrequent => _times.values.any((times) => times > 3);

  bool _isSameAs(NotedDuty other) =>
      meaning != null && meaning == other.meaning;
}

/// The duties somebody wrote in a calendar of their phone, told from
/// everything else in it by their titles.
class DutyNotes {
  DutyNotes._(this.duties, this._noted, this.unclear);

  /// Picks the duties out of [notes] for someone who uses [types]. Titles
  /// [known] from another time count as what they stood for then.
  factory DutyNotes.find(
    Iterable<CalendarNote> notes, {
    required Iterable<DutyType> types,
    KnownSigns known = const KnownSigns(),
  }) {
    final byId = {for (final type in types) type.id: type};
    final meanings = meaningsOf(types);
    final words = _wordsOf(meanings);
    NotedDuty dutyOf(String title, SignAnswer? answer) {
      final meaning = answer == null
          ? words[title.toUpperCase()] ?? _spelledOut(title, words)
          : meanings.firstWhere((meaning) => meaning.typeId == answer.typeId);
      final type = byId[meaning?.typeId];
      return NotedDuty._(
        title,
        meaning,
        isShift: type == null || !type.isOff && type.kind != DutyKind.education,
      );
    }

    final titles = <String, NotedDuty>{};
    for (final note in notes) {
      final title = bareTitle(note.title);
      if (title.isEmpty) continue;
      final answer = known.answerFor(
        WrittenSign(title),
        isUsable: byId.containsKey,
      );
      // Somebody said that it is no duty.
      if (answer == const SignAnswer.none()) continue;
      final duty = titles.putIfAbsent(
        title.toUpperCase(),
        () => dutyOf(title, answer),
      );
      duty
        .._times.update(
          _monthOf(note.firstDay),
          (times) => times + 1,
          ifAbsent: () => 1,
        )
        .._isLong = duty._isLong && note.isLong
        ..days.addAll(_daysOf(note));
    }

    final named = [
      for (final duty in titles.values)
        if (duty.meaning != null &&
            (!_everyday.contains(duty.title) ||
                duty._isFrequent && duty._isLong))
          duty,
    ];
    // Leaves and days off are written down by people without a roster too.
    final rosters = _monthsWith(4, [
      for (final duty in named)
        if (duty._isShift) duty,
    ]);
    for (final duty in named) {
      duty.days.removeWhere((day) => !rosters.contains(_monthOf(day)));
    }
    final taken = {for (final duty in named) ...duty.days};

    // One nobody knows is a duty too if it is short and often there, and if
    // the others leave its days free.
    final unknown = [
      for (final duty in titles.values)
        if (duty.meaning == null &&
            duty._isFrequent &&
            duty._isLong &&
            duty.title.runes.length <= 4 &&
            duty.days.intersection(taken).length * 2 < duty.days.length)
          duty,
    ]..sort((a, b) => b.days.length.compareTo(a.days.length));
    final others = unknown.take(8).toList();
    if (taken.isEmpty && !_isRoster(others)) others.clear();
    return DutyNotes._settled(named, others, taken);
  }

  /// One duty a day. Two that say different things leave it open.
  factory DutyNotes._settled(
    List<NotedDuty> named,
    List<NotedDuty> others,
    Set<DateTime> taken,
  ) {
    final days = <DateTime, NotedDuty>{};
    final noted = <DateTime, List<NotedDuty>>{};
    final unclear = <DateTime>{};
    void put(NotedDuty duty, {bool yields = false}) {
      for (final day in duty.days) {
        final before = days[day];
        if (before == null) {
          days[day] = duty;
        } else if (yields) {
          continue;
        } else if (!before._isSameAs(duty)) {
          unclear.add(day);
        }
        noted.putIfAbsent(day, () => []).add(duty);
      }
    }

    // A training is often on a day somebody works as well.
    bool isTraining(NotedDuty duty) =>
        duty.meaning?.duty == CaptureDuty.training;
    named.where((duty) => !isTraining(duty)).forEach(put);
    for (final duty in named.where(isTraining)) {
      put(duty, yields: true);
    }
    for (final duty in others) {
      duty.days.removeAll(taken);
      put(duty);
    }
    return DutyNotes._(days, noted, unclear);
  }

  /// The duties in [notes], apart for each person who has some there: many
  /// share a calendar with somebody who works shifts too. Two calendars that
  /// say different things for the same days are of two people; those that
  /// leave each other's days free, such as one for each duty, are of one.
  /// With each come the calendars it is from, the fullest first.
  static List<({List<String> calendars, DutyNotes notes})> byPerson(
    Iterable<CalendarNote> notes, {
    required Iterable<DutyType> types,
    KnownSigns known = const KnownSigns(),
  }) {
    final byCalendar = <String, List<CalendarNote>>{};
    for (final note in notes) {
      byCalendar.putIfAbsent(note.calendar, () => []).add(note);
    }
    DutyNotes find(List<String> calendars) => DutyNotes.find(
      [for (final calendar in calendars) ...byCalendar[calendar]!],
      types: types,
      known: known,
    );

    // One for each duty is no roster on its own, but it is together with the
    // others.
    final all = find(byCalendar.keys.toList());
    final duties = {
      for (final MapEntry(key: calendar, value: notes) in byCalendar.entries)
        calendar: switch (find([calendar]).duties) {
          final own when own.isNotEmpty => own,
          _ => all._among(notes),
        },
    }..removeWhere((_, duties) => duties.isEmpty);
    final people = <List<String>>[];
    final calendars = duties.keys.toList()
      ..sort((a, b) => duties[b]!.length.compareTo(duties[a]!.length));
    for (final calendar in calendars) {
      bool isOf(List<String> person) => person.every(
        (other) => !_isAtOdds(duties[calendar]!, duties[other]!),
      );
      final person = people.where(isOf).firstOrNull;
      if (person == null) {
        people.add([calendar]);
      } else {
        person.add(calendar);
      }
    }
    return [
      for (final person in people)
        if (find(person) case final found when found.duties.isNotEmpty)
          (calendars: person, notes: found),
    ];
  }

  /// Those of [notes] that are a duty in anybody's roster, and of them the ones
  /// that say what is in [roster] anyway, as with somebody who keeps their
  /// duties in the phone's calendar as well. What another person wrote there is
  /// not their own, not even for the days on which both are on the same duty.
  static ({List<CalendarNote> all, List<CalendarNote> own}) dutiesAmong(
    Iterable<CalendarNote> notes, {
    required DutyRoster roster,
    KnownSigns known = const KnownSigns(),
  }) {
    bool isSame(DateTime day, NotedDuty duty) =>
        duty.meaning != null &&
        duty.meaning!.typeId == roster.dayOf(day).typeId;
    bool isOwner(DutyNotes notes) {
      final same = notes.duties.entries.where((duty) {
        return isSame(duty.key, duty.value);
      }).length;
      final other = notes.duties.keys.where((day) {
        return roster.dayOf(day).typeId != null;
      }).length;
      return same >= 3 && same * 5 >= other * 4;
    }

    final all = <CalendarNote>[];
    final own = <CalendarNote>[];
    final people = byPerson(notes, types: roster.types.values, known: known);
    for (final (:calendars, notes: found) in people) {
      final isTheirs = isOwner(found);
      for (final note in notes) {
        if (!calendars.contains(note.calendar)) continue;
        final title = bareTitle(note.title).toUpperCase();
        final duties = {
          for (final day in _daysOf(note))
            day: found._noted[day]
                ?.where((duty) => duty.title.toUpperCase() == title)
                .firstOrNull,
        };
        if (duties.containsValue(null)) continue;
        all.add(note);
        if (isTheirs &&
            duties.entries.every((duty) => isSame(duty.key, duty.value!))) {
          own.add(note);
        }
      }
    }
    return (all: all, own: own);
  }

  /// What of [notes] is a duty here, by its days.
  Map<DateTime, NotedDuty> _among(List<CalendarNote> notes) {
    final titles = {for (final note in notes) bareTitle(note.title)};
    final days = {for (final note in notes) ..._daysOf(note)};
    return {
      for (final day in days)
        day: ?_noted[day]
            ?.where((duty) => titles.contains(duty.title))
            .firstOrNull,
    };
  }

  static bool _isAtOdds(
    Map<DateTime, NotedDuty> a,
    Map<DateTime, NotedDuty> b,
  ) {
    bool isOdd(DateTime day) => switch (b[day]) {
      final other? => !a[day]!._isSameAs(other),
      null => false,
    };
    final odd = a.keys.where(isOdd).length;
    return odd >= 3 && odd * 5 >= math.min(a.length, b.length);
  }

  /// The duty written on each day.
  final Map<DateTime, NotedDuty> duties;

  /// The first and the last day that has one. There is at least one.
  late final DateTime firstDay = duties.keys.reduce(
    (a, b) => a.isBefore(b) ? a : b,
  );
  late final DateTime lastDay = duties.keys.reduce(
    (a, b) => a.isAfter(b) ? a : b,
  );

  /// Everything that is written on each day and stands for a duty.
  final Map<DateTime, List<NotedDuty>> _noted;

  List<String> titlesOn(DateTime day) => [
    for (final duty in _noted[day] ?? const <NotedDuty>[]) duty.title,
  ];

  /// The days on which that is not the same duty.
  final Set<DateTime> unclear;

  /// The months that have [least] days or more with one of [duties].
  static Set<DateTime> _monthsWith(int least, List<NotedDuty> duties) {
    final months = <DateTime, int>{};
    for (final day in {for (final duty in duties) ...duty.days}) {
      months.update(_monthOf(day), (days) => days + 1, ifAbsent: () => 1);
    }
    return {
      for (final MapEntry(key: month, value: days) in months.entries)
        if (days >= least) month,
    };
  }

  /// Whether titles nobody knows look like a roster: more than one of them,
  /// for much of a month, and hardly ever two on one day.
  static bool _isRoster(List<NotedDuty> duties) {
    final all = [for (final duty in duties) ...duty.days];
    return duties.length > 1 &&
        _monthsWith(12, duties).isNotEmpty &&
        all.length < all.toSet().length * 1.1;
  }

  static DateTime _monthOf(DateTime day) => DateTime.utc(day.year, day.month);

  /// Nobody is on one duty for months on end.
  static Iterable<DateTime> _daysOf(CalendarNote note) => Iterable.generate(
    31,
    (index) => DutyRoster.dayAfter(note.firstDay, index),
  ).takeWhile((day) => !day.isAfter(note.lastDay));

  /// Words that name a duty and just as well something to do that day. They
  /// count only where they are there again and again, all day long.
  static const _everyday = {'저녁', '낮', '밤', '중간', '이브'};

  /// Longer ways to write a duty, which no mark on a picture has room for.
  static const _longWords = {
    CaptureDuty.day: ['DAY SHIFT'],
    CaptureDuty.evening: ['EVENING', 'EVENING SHIFT'],
    CaptureDuty.night: ['NIGHT SHIFT'],
    CaptureDuty.off: ['DAY OFF', '쉬는날', '쉬는 날'],
    CaptureDuty.leave: ['ANNUAL LEAVE', '연차휴가'],
    CaptureDuty.training: ['EDUCATION', '필수교육'],
  };

  static Map<String, CaptureMeaning> _wordsOf(List<CaptureMeaning> meanings) {
    final words = <String, CaptureMeaning>{};
    for (final meaning in meanings) {
      for (final word in {...meaning.words, ...?_longWords[meaning.duty]}) {
        words.putIfAbsent(bareTitle(word).toUpperCase(), () => meaning);
      }
    }
    return words;
  }

  /// What a title says that names one duty in several ways, such as
  /// 'N 나이트'.
  static CaptureMeaning? _spelledOut(
    String title,
    Map<String, CaptureMeaning> words,
  ) {
    final parts = title.toUpperCase().split(' ');
    // Not a duty, but the day everything has been leading up to.
    if (parts.length < 2 || title.toUpperCase() == 'D DAY') return null;
    final meanings = {for (final part in parts) words[part]};
    return meanings.length == 1 ? meanings.single : null;
  }

  /// [title] without its hours, brackets, pictures and the word for work:
  /// 'D', for '[근무] D 07:00~15:00'. A single number stays: 'D-7' is no duty.
  static String bareTitle(String title) {
    final bare = title
        .replaceAll(_hours, ' ')
        .replaceAll(_pictures, ' ')
        .replaceAll(RegExp(r'[\[\](){}<>:~|·•\-–—_/,.!]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final word = bare.replaceAll(RegExp(r'^(근무|듀티)\s+|\s*(근무|듀티)$'), '').trim();
    if (word.isNotEmpty) return word;
    // A picture may be all there is.
    return bare.isEmpty ? title.trim() : bare;
  }

  /// '7시', '07:00' and '07-15', but no number on its own.
  static final _hours = RegExp(
    r'\d{1,2}(:?\d{2}|시)?\s*[-~–—]\s*\d{1,2}(:?\d{2}|시)?|\d{1,2}(:\d{2}|시)',
  );

  static final _pictures = RegExp(
    r'[\u200d\ufe0e\ufe0f\u{1f000}-\u{1faff}\u2190-\u21ff\u2300-\u27bf\u2b00-\u2bff]',
    unicode: true,
  );
}
