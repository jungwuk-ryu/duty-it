import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// What the signs in the calendar of someone who uses [types] may stand for.
List<CaptureMeaning> meaningsOf(Iterable<DutyType> types) {
  final left = [...types];
  final meanings = <CaptureMeaning>[];
  for (final duty in CaptureDuty.values) {
    bool isNamedSo(DutyType type) =>
        !type.isBuiltIn &&
        (duty.words.contains(type.letter) || duty.words.contains(type.name));
    // One the ward made itself goes before the one everybody has.
    final type =
        left.where(isNamedSo).firstOrNull ??
        left.where((type) => type.id == duty.builtIn).firstOrNull;
    left.remove(type);
    meanings.add(
      CaptureMeaning(
        {...duty.words, ?type?.letter, ?type?.name},
        duty: duty,
        typeId: type?.id,
      ),
    );
  }
  return [
    ...meanings,
    for (final type in left)
      CaptureMeaning({type.letter, type.name}, typeId: type.id),
  ];
}

/// A sign that stands for the same everywhere in what is brought in.
class ImportSign {
  ImportSign._(this.sign, {required this.month, required this.day, this.box});

  final DutySign sign;

  /// A day it can be shown on, and where it is on the picture there.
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
  ImportMonth._(this._month, {required this.picture, required this.reading});

  /// Its first day. A picture may fit more than one month.
  DateTime get month => _month;
  DateTime _month;

  /// Which of the pictures it was read from, from 0.
  final int picture;
  final CaptureReading reading;

  /// Whether it is known which month this is: the picture says so, it can be
  /// no other, or somebody chose it.
  bool get isMonthSure =>
      reading.isMonthWritten || _isChosen || reading.months.length < 2;
  bool _isChosen = false;

  /// The sign of each day.
  late final List<ImportSign?> _signs;

  /// What days were set to by hand. Null is a day left empty.
  final _corrections = <int, String?>{};

  /// Whether days without a duty are days off. Null as long as nobody said.
  bool? _fillsRest;

  /// Whether days that have another duty already keep it.
  bool keepsRoster = false;

  int get length => reading.length;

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

/// Months read from another calendar, before anything of them is in the
/// roster: what each sign stands for, which days are not clear, and what was
/// put right by hand.
class DutyImport {
  DutyImport._(
    this.months,
    this.signs, {
    required this.unreadable,
    required this.doubles,
    required this.blanks,
    required this._off,
  });

  /// Puts together what was read from some pictures, one [CaptureReading] for
  /// each and null for one without a calendar.
  factory DutyImport.ofCaptures(
    List<CaptureReading?> readings, {
    required KnownSigns known,
    required Iterable<DutyType> types,
  }) {
    final (months, doubles) = _settle([
      for (final (index, reading) in readings.indexed)
        if (_isUsable(reading) && reading!.marks.isNotEmpty)
          ImportMonth._(reading.months.first, picture: index, reading: reading),
    ]);
    final signs = <ImportSign>[];
    for (final month in months) {
      final own = <ImportSign>[];
      for (final (index, mark) in month.reading.marks.indexed) {
        final look = DrawnSign(mark.look);
        var sign = signs
            .where((other) => other.sign.isSameAs(look))
            .firstOrNull;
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
        if (month.reading.guesses[index] case final guess?
            when _isBetter(guess, sign._guess)) {
          sign._guess = guess;
        }
        own.add(sign);
      }
      month._signs = [
        for (final day in month.reading.days)
          day.mark == null ? null : own[day.mark!],
      ];
    }
    final usable = {for (final type in types) type.id};
    for (final sign in signs) {
      final guess = sign._guess;
      if (known.answerFor(sign.sign, isUsable: usable.contains)
          case final answer?) {
        sign
          ..answer = answer
          .._isRemembered = true;
      } else if (guess != null && guess.isSure) {
        if (guess.meaning.typeId case final id?) {
          sign.answer = SignAnswer.duty(id);
        }
      }
      // One that is on a single day is settled with that day.
      sign._isAsked = sign.answer == null && sign.count > 1;
    }
    signs.sort((a, b) => b.count.compareTo(a.count));
    return DutyImport._(
      months,
      signs,
      unreadable: readings.where((reading) => !_isUsable(reading)).length,
      doubles: doubles,
      blanks: readings
          .where((reading) => _isUsable(reading) && reading!.marks.isEmpty)
          .length,
      off: usable.contains(CaptureDuty.off.builtIn)
          ? CaptureDuty.off.builtIn
          : types.where((type) => type.kind == DutyKind.off).firstOrNull?.id,
    );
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
        month.reading.days.where((day) => day.mark != null).length;
    ImportMonth? of(DateTime month) =>
        months.where((other) => other.month == month).firstOrNull;

    for (final month in found) {
      final other = of(month.month);
      if (other == null) {
        months.add(month);
        continue;
      }
      final isNamed = month.reading.isMonthWritten;
      if (isNamed && other.reading.isMonthWritten) {
        doubles++;
        if (marked(month) > marked(other)) {
          months[months.indexOf(other)] = month;
        }
        continue;
      }
      final guessed = isNamed ? other : month;
      final next = guessed.reading.months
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
    if (_isUnsure(month, day)) return null;
    if (!_isBare(month, day)) return signOn(month, day)?.typeId;
    return fillsRest(month) ? _off : null;
  }

  /// What the sign on [day] of [month] stands for, however hard it was to
  /// read.
  String? guessOn(ImportMonth month, int day) => signOn(month, day)?.typeId;

  bool _isUnsure(ImportMonth month, int day) =>
      month.reading.days[day - 1].isUnsure;

  /// Whether nothing on [day] stands for a duty.
  bool _isBare(ImportMonth month, int day) {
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
  /// say something else.
  List<int> openDays(ImportMonth month, {DutyRoster? roster}) {
    final bare = bareDays(month).length;
    final isNearlyFull = bare <= _few && bare <= month.length * .4;
    bool isOpen(int day) {
      if (month.isCorrected(day)) return false;
      if (roster?.dayOf(month.dateOf(day)).typeId case final known?) {
        final guess = guessOn(month, day);
        return _isUnsure(month, day) &&
            !month.keepsRoster &&
            guess != null &&
            guess != known;
      }
      if (_isUnsure(month, day)) return true;
      return _isBare(month, day)
          ? isNearlyFull
          : signOn(month, day)!.answer == null;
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
    bool isFree(DateTime choice) {
      if (choice == month.month) return false;
      final holder = months.where((other) => other.month == choice).firstOrNull;
      return holder == null ||
          !holder.isMonthSure && holder.reading.months.contains(month.month);
    }

    return [month.month, ...month.reading.months.where(isFree).take(4)];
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
