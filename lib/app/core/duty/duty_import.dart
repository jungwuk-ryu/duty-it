import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// Where duties are brought in from.
enum ImportSource {
  /// Captures of the calendar somebody used until now.
  captures,

  /// A photo of the ward's roster.
  photo,

  /// The phone's own calendar.
  phone,
}

/// A sign that stands for the same everywhere in what is brought in.
class ImportSign {
  ImportSign._(this.sign, {required this.month, required this.day, this.box});

  final DutySign sign;

  /// A day it can be shown on, and where it is on the picture there, if there
  /// is one.
  final ImportMonth month;
  final int day;
  final CaptureBox? box;

  /// How many days have it.
  int count = 0;

  /// What it looks most like.
  CaptureGuess? _guess;

  /// What it stands for. Null as long as nobody knows.
  SignAnswer? answer;

  /// Whether it has to be asked for.
  bool get isAsked => _isAsked;
  bool _isAsked = false;

  /// Whether it is known from another time.
  bool get isRemembered => _isRemembered;
  bool _isRemembered = false;

  String? get typeId => answer?.typeId;

  /// The duty to offer first: what it looks like, if it does somewhat.
  String? get hint => switch (_guess) {
    final guess? when guess.score > .62 => guess.meaning.typeId,
    _ => null,
  };

  /// What it says, where that is known for sure.
  String? get word => switch (sign) {
    WrittenSign(:final title) => title,
    DrawnSign() => _guess != null && _guess!.isSure ? _guess!.word : null,
  };
}

/// A month on its way into the roster.
class ImportMonth {
  ImportMonth._(this._month, {this.picture, this.reading, this._notes});

  /// Its first day. A picture may fit more than one month.
  DateTime get month => _month;
  DateTime _month;

  /// Which of the pictures it was read from, from 0, and what that one says.
  /// Null for a month that was found in the phone's calendar.
  final int? picture;
  final CaptureReading? reading;
  final DutyNotes? _notes;

  /// Whether it is known which month this is: the picture says so, it can be
  /// no other, or somebody chose it.
  bool get isMonthSure => switch (reading) {
    final reading? =>
      reading.isMonthWritten || _isChosen || reading.months.length < 2,
    null => true,
  };
  bool _isChosen = false;

  /// The sign of each day.
  late final List<ImportSign?> _signs;

  /// The days that were read. What somebody wrote down begins and ends one
  /// day, and nothing is known about those before and after. Only a few left
  /// at an end of the month are taken for days with nothing on them.
  late final (int, int) _span = () {
    final notes = _notes;
    if (notes == null) return (1, length);
    bool isRead(int day) {
      final date = dateOf(day);
      return !date.isBefore(notes.firstDay) && !date.isAfter(notes.lastDay);
    }

    var (first, last) = (1, length);
    while (!isRead(first)) {
      first++;
    }
    while (!isRead(last)) {
      last--;
    }
    return (
      first - 1 <= DutyImport._few ? 1 : first,
      length - last <= DutyImport._few ? length : last,
    );
  }();

  bool _covers(int day) => day >= _span.$1 && day <= _span.$2;

  /// Whether the sign on [day] was hard to read, or not the only one.
  bool isUnsure(int day) =>
      reading?.days[day - 1].isUnsure ?? _notes!.unclear.contains(dateOf(day));

  /// What is written on [day] and stands for a duty, in the phone's calendar.
  List<String> titlesOn(int day) => _notes?.titlesOn(dateOf(day)) ?? const [];

  /// What days were set to by hand. Null is a day left empty.
  final _corrections = <int, String?>{};

  /// Whether days without a duty are days off. Null as long as nobody said.
  bool? _fillsRest;

  /// Whether days that have another duty already keep it.
  bool keepsRoster = false;

  int get length => reading?.length ?? DutyRoster.daysIn(month);

  DateTime dateOf(int day) => DateTime.utc(month.year, month.month, day);

  bool isCorrected(int day) => _corrections.containsKey(day);

  int get _signed => _signs.nonNulls.length;
}

/// How a month that is brought in differs from the roster.
typedef ImportDifference = ({
  /// How many of its days have a duty in the roster.
  int known,

  /// Those of them that would get another.
  List<int> changed,

  /// The days that have none and would get one.
  List<int> added,
});

/// Months read from pictures or from the phone's calendar, before anything of
/// them is in the roster: what each sign stands for, which days are not clear,
/// and what was put right by hand.
class DutyImport {
  DutyImport._(
    this.source,
    this.months,
    this.signs, {
    this.unreadable = 0,
    this.doubles = 0,
    this.blanks = 0,
    required this._off,
  });

  /// Puts together what was read from some pictures, one [CaptureReading] for
  /// each and null for one without a calendar.
  factory DutyImport.ofCaptures(
    List<CaptureReading?> readings, {
    required KnownSigns known,
    required Iterable<DutyType> types,
    ImportSource source = ImportSource.captures,
  }) {
    final (months, doubles) = _settle([
      for (final (index, reading) in readings.indexed)
        if (_isUsable(reading) && reading!.marks.isNotEmpty)
          ImportMonth._(reading.months.first, picture: index, reading: reading),
    ]);
    final signs = <ImportSign>[];
    for (final month in months) {
      final own = <ImportSign>[];
      final before = [...signs];
      final CaptureReading(:marks, :guesses, :days) = month.reading!;
      for (final (index, mark) in marks.indexed) {
        final look = DrawnSign(mark.look);
        // What was told apart on one picture is not the same because another
        // one has something like it.
        var sign = _nearest(look, guesses[index], [
          for (final other in before)
            if (!own.contains(other)) other,
        ]);
        if (sign == null) {
          sign = ImportSign._(
            look,
            month: month,
            day: mark.sample,
            box: mark.box,
          );
          signs.add(sign);
        }
        sign.count += mark.days.length;
        if (guesses[index] case final guess?
            when _isBetter(guess, sign._guess)) {
          sign._guess = guess;
        }
        own.add(sign);
      }
      month._signs = [
        for (final day in days) day.mark == null ? null : own[day.mark!],
      ];
    }
    return DutyImport._explained(
      source,
      months,
      signs,
      known: known,
      types: types,
      unreadable: readings.where((reading) => !_isUsable(reading)).length,
      doubles: doubles,
      blanks: readings
          .where((reading) => _isUsable(reading) && reading!.marks.isEmpty)
          .length,
    );
  }

  /// Takes over the duties found in the phone's calendar.
  factory DutyImport.ofNotes(
    DutyNotes notes, {
    required KnownSigns known,
    required Iterable<DutyType> types,
  }) {
    final counts = <DateTime, int>{};
    for (final day in notes.duties.keys) {
      final month = DateTime.utc(day.year, day.month);
      counts.update(month, (count) => count + 1, ifAbsent: () => 1);
    }
    final months = [
      for (final MapEntry(key: month, value: count) in counts.entries)
        if (count >= _few) ImportMonth._(month, notes: notes),
    ]..sort((a, b) => a.month.compareTo(b.month));

    final signs = <NotedDuty, ImportSign>{};
    for (final month in months) {
      ImportSign? signOf(int day) {
        final duty = notes.duties[month.dateOf(day)];
        if (duty == null) return null;
        final sign = signs.putIfAbsent(duty, () {
          final sign = ImportSign._(
            WrittenSign(duty.title),
            month: month,
            day: day,
          );
          if (duty.meaning case final meaning?) {
            sign._guess = CaptureGuess(
              meaning,
              duty.title,
              score: 1,
              isSure: true,
            );
          }
          return sign;
        });
        sign.count++;
        return sign;
      }

      month._signs = [
        for (var day = 1; day <= month.length; day++) signOf(day),
      ];
    }
    return DutyImport._explained(
      ImportSource.phone,
      months,
      signs.values.toList(),
      known: known,
      types: types,
    );
  }

  /// Answers for [signs] what is known about them already.
  factory DutyImport._explained(
    ImportSource source,
    List<ImportMonth> months,
    List<ImportSign> signs, {
    required KnownSigns known,
    required Iterable<DutyType> types,
    int unreadable = 0,
    int doubles = 0,
    int blanks = 0,
  }) {
    final usable = {for (final type in types) type.id};
    final remembered = known.answersFor([
      for (final sign in signs) sign.sign,
    ], isUsable: usable.contains);
    for (final (index, sign) in signs.indexed) {
      final guess = sign._guess;
      final seems = guess != null && guess.isSure ? guess.meaning.typeId : null;
      if (remembered[index] case (
        :final answer,
        :final isExact,
        :final isDoubtful,
      )) {
        // Where it only looks nearly like then, it must not read as another.
        final reads = seems ?? sign.hint;
        final isLikely = reads == null
            ? !isDoubtful
            : reads == answer.typeId && (seems != null || !isDoubtful);
        if (isExact || isLikely) {
          sign
            ..answer = answer
            .._isRemembered = true;
        }
      } else if (seems != null) {
        sign.answer = SignAnswer.duty(seems);
      }
      // One that is on a single day is settled with that day.
      sign._isAsked = sign.answer == null && sign.count > 1;
    }
    signs.sort((a, b) => b.count.compareTo(a.count));
    return DutyImport._(
      source,
      months,
      signs,
      unreadable: unreadable,
      doubles: doubles,
      blanks: blanks,
      off: usable.contains(CaptureDuty.off.builtIn)
          ? CaptureDuty.off.builtIn
          : types.where((type) => type.kind == DutyKind.off).firstOrNull?.id,
    );
  }

  /// The one of [signs] that is the same as [sign] on another picture. Two
  /// that surely read as something else are not.
  static ImportSign? _nearest(
    DutySign sign,
    CaptureGuess? guess,
    List<ImportSign> signs,
  ) {
    (ImportSign, double)? nearest;
    for (final other in signs) {
      final distance = other.sign.distanceTo(sign);
      if (distance == null || nearest != null && distance >= nearest.$2) {
        continue;
      }
      final its = other._guess;
      if (guess != null &&
          its != null &&
          guess.isSure &&
          its.isSure &&
          guess.meaning != its.meaning) {
        continue;
      }
      nearest = (other, distance);
    }
    return nearest?.$1;
  }

  static bool _isUsable(CaptureReading? reading) =>
      reading != null && reading.months.isNotEmpty;

  static bool _isBetter(CaptureGuess guess, CaptureGuess? than) =>
      than == null ||
      guess.isSure && !than.isSure ||
      guess.isSure == than.isSure && guess.score > than.score;

  /// Two pictures of one month: the one that shows more is taken. Where one of
  /// them does not name its month, it must be another that looks the same.
  static (List<ImportMonth>, int) _settle(List<ImportMonth> found) {
    final months = <ImportMonth>[];
    var doubles = 0;
    int marked(ImportMonth month) =>
        month.reading!.days.where((day) => day.mark != null).length;
    ImportMonth? of(DateTime month) =>
        months.where((other) => other.month == month).firstOrNull;

    for (final month in found) {
      final other = of(month.month);
      if (other == null) {
        months.add(month);
        continue;
      }
      final isNamed = month.reading!.isMonthWritten;
      if (isNamed && other.reading!.isMonthWritten) {
        doubles++;
        if (marked(month) > marked(other)) {
          months[months.indexOf(other)] = month;
        }
        continue;
      }
      final guessed = isNamed ? other : month;
      final next = guessed.reading!.months
          .where((month) => of(month) == null)
          .firstOrNull;
      if (next != null) {
        guessed._month = next;
        months.add(month);
      } else {
        doubles++;
        if (isNamed) months[months.indexOf(other)] = month;
      }
    }
    months.sort((a, b) => a.month.compareTo(b.month));
    return (months, doubles);
  }

  final ImportSource source;

  /// The earliest first.
  final List<ImportMonth> months;

  /// The most common first.
  final List<ImportSign> signs;

  /// How many pictures have no calendar on them.
  final int unreadable;

  /// How many show a month that another one shows better.
  final int doubles;

  /// How many show a calendar with nothing on it.
  final int blanks;

  /// The duty days off get.
  final String? _off;

  // ---------- Signs ----------

  /// The signs somebody has to explain.
  List<ImportSign> get questions => [
    for (final sign in signs)
      if (sign.isAsked) sign,
  ];

  /// The ones that explained themselves.
  List<ImportSign> get recognized => [
    for (final sign in signs)
      if (!sign.isAsked && sign.answer != null) sign,
  ];

  bool get isAnswered => questions.every((sign) => sign.answer != null);

  void answer(ImportSign sign, SignAnswer answer) => sign
    ..answer = answer
    .._isRemembered = false;

  /// What was learned about the signs, to be kept for the next time.
  Iterable<(DutySign, SignAnswer)> get lessons sync* {
    for (final sign in signs) {
      if (sign.answer case final answer?) {
        yield (sign.sign, answer);
      } else if (sign.month._corrections[sign.day] case final id?) {
        // One on a single day was explained by setting that day.
        yield (sign.sign, SignAnswer.duty(id));
      }
    }
  }

  // ---------- Days ----------

  /// The sign on [day] of [month], null for none.
  ImportSign? signOn(ImportMonth month, int day) => month._signs[day - 1];

  /// The days of its own month that have [sign].
  List<int> daysWith(ImportSign sign) => [
    for (final (index, other) in sign.month._signs.indexed)
      if (other == sign) index + 1,
  ];

  /// The duty [day] of [month] gets. Null for none, and for a day that was
  /// hard to read as long as nobody looked at it: what it seems to be is its
  /// [guessOn].
  String? dutyOn(ImportMonth month, int day) {
    if (month.isCorrected(day)) return month._corrections[day];
    if (month.isUnsure(day)) return null;
    if (!_isBare(month, day)) return signOn(month, day)?.typeId;
    return fillsRest(month) ? _off : null;
  }

  /// What the sign on [day] of [month] stands for, however hard it was to
  /// read.
  String? guessOn(ImportMonth month, int day) => signOn(month, day)?.typeId;

  /// Whether nothing on [day] stands for a duty.
  bool _isBare(ImportMonth month, int day) {
    if (!month._covers(day)) return false;
    final sign = signOn(month, day);
    return sign == null || sign.answer == const SignAnswer.none();
  }

  List<int> bareDays(ImportMonth month) => [
    for (var day = 1; day <= month.length; day++)
      if (_isBare(month, day)) day,
  ];

  /// Whether the days of [month] without a duty become days off. Some
  /// calendars leave those empty; it shows where many are and no sign stands
  /// for a day off.
  bool fillsRest(ImportMonth month) {
    if (!canFillRest(month)) return false;
    return month._fillsRest ??
        (month._signed >= 8 &&
            isAnswered &&
            signs.every((sign) => sign.typeId != _off));
  }

  /// Whether it is worth asking: a day or two without a duty are looked at
  /// one by one.
  bool canFillRest(ImportMonth month) =>
      _off != null && bareDays(month).length > _few;

  void fillRest(ImportMonth month, {required bool fills}) =>
      month._fillsRest = fills;

  static const _few = 4;

  /// The days of [month] somebody should look at: signs that were hard to
  /// read, and the few days without one in a month that is otherwise full.
  /// Those the [roster] knows already are left out, unless the sign seems to
  /// say something else, or says nothing while other days are to change.
  List<int> openDays(ImportMonth month, {DutyRoster? roster}) {
    final bare = bareDays(month).length;
    final isNearlyFull = bare <= _few && bare <= month.length * .4;
    final isOutdated =
        roster != null &&
        !month.keepsRoster &&
        differenceFrom(roster, month).changed.isNotEmpty;
    bool isOpen(int day) {
      if (month.isCorrected(day) || !month._covers(day)) return false;
      final isUnsure = month.isUnsure(day);
      final isUnclear =
          isUnsure ||
          (_isBare(month, day)
              ? isNearlyFull
              : signOn(month, day)!.answer == null);
      final known = roster?.dayOf(month.dateOf(day)).typeId;
      if (!isUnclear || known == null) return isUnclear;
      if (month.keepsRoster) return false;
      final guess = isUnsure ? guessOn(month, day) : null;
      return guess == null ? isOutdated : guess != known;
    }

    return [
      for (var day = 1; day <= month.length; day++)
        if (isOpen(day)) day,
    ];
  }

  /// Sets [day] of [month] by hand, null to leave it empty.
  void correct(ImportMonth month, int day, String? typeId) =>
      month._corrections[day] = typeId;

  /// The months [month] may be: what it is taken for, then the others, the
  /// likeliest first. One that another picture shows is among them only if the
  /// two can trade places.
  List<DateTime> choicesFor(ImportMonth month) {
    final choices = month.reading?.months ?? const [];
    bool isFree(DateTime choice) {
      if (choice == month.month) return false;
      final holder = months.where((other) => other.month == choice).firstOrNull;
      return holder == null ||
          !holder.isMonthSure && holder.reading!.months.contains(month.month);
    }

    return [month.month, ...choices.where(isFree).take(4)];
  }

  /// Says that [month] is [to], one of the [choicesFor] it.
  void move(ImportMonth month, DateTime to) {
    for (final other in months) {
      if (other != month && other.month == to) other._month = month.month;
    }
    month
      .._month = to
      .._isChosen = true;
    months.sort((a, b) => a.month.compareTo(b.month));
  }

  // ---------- Into the roster ----------

  ImportDifference differenceFrom(DutyRoster roster, ImportMonth month) {
    var known = 0;
    final changed = <int>[];
    final added = <int>[];
    for (var day = 1; day <= month.length; day++) {
      final was = roster.dayOf(month.dateOf(day)).typeId;
      final now = dutyOn(month, day);
      if (was != null) known++;
      if (now == null || now == was) continue;
      (was == null ? added : changed).add(day);
    }
    return (known: known, changed: changed, added: added);
  }

  /// What to put into [roster]. Days without a duty stay as they are there,
  /// and so do those that have the same.
  Map<DateTime, String> dutiesFor(DutyRoster roster) => {
    for (final month in months)
      for (final day in _daysFor(roster, month))
        month.dateOf(day): dutyOn(month, day)!,
  };

  /// The months of which something goes into [roster].
  List<ImportMonth> monthsFor(DutyRoster roster) => [
    for (final month in months)
      if (_daysFor(roster, month).isNotEmpty) month,
  ];

  List<int> _daysFor(DutyRoster roster, ImportMonth month) {
    final (:changed, :added, known: _) = differenceFrom(roster, month);
    return [...added, if (!month.keepsRoster) ...changed];
  }
}
