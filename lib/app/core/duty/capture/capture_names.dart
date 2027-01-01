import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// The duties nurses write on a calendar, whatever word they use for them.
enum CaptureDuty {
  day('D', ['D', 'Day', 'DAY', '데이', '데', '주간', '낮']),
  evening('E', ['E', 'Eve', 'EVE', '이브닝', '이브', '이', '저녁']),
  night('N', ['N', 'Nig', 'NIG', 'Night', '나이트', '나', '야간', '밤']),
  off('O', ['O', 'OF', 'Off', 'OFF', 'off', 'NO', '오프', '오', '휴무', '휴', '비번']),
  leave('V', ['V', 'VAC', 'Vac', '연차', '연', '휴가', 'H-Vac']),
  training('T', ['T', 'Tra', 'EDU', '교육', '교', '보수']),
  mid(null, ['M', 'Mid', 'MID', 'MD', '미드', '중간']),
  office(null, ['S', '상근', '상']),
  onDuty(null, ['당직', '당']);

  const CaptureDuty(this.builtIn, this.words);

  /// The id of the duty every roster has for it, if any.
  final String? builtIn;
  final List<String> words;

  /// Whether it is one of the three that go around the clock.
  bool get isShift => this == day || this == evening || this == night;
}

/// Something a mark may stand for: a duty of the roster, or one that many
/// wards have and this roster does not know yet.
class CaptureMeaning {
  const CaptureMeaning(this.words, {this.duty, this.typeId});

  final Set<String> words;
  final CaptureDuty? duty;

  /// The duty of the roster it stands for. Null where there is none yet.
  final String? typeId;

  /// What the marks of someone with nothing but the usual duties stand for.
  static final usual = [
    for (final duty in CaptureDuty.values)
      CaptureMeaning(duty.words.toSet(), duty: duty, typeId: duty.builtIn),
  ];

  /// [meanings] as the roster of a ward writes them, which puts the number of a
  /// team behind the letter of a shift, as in `D1`, and may strike a day off
  /// out. A duty that is called so itself keeps the word.
  static List<CaptureMeaning> inTeams(List<CaptureMeaning> meanings) {
    final taken = {for (final meaning in meanings) ...meaning.words};
    return [
      for (final meaning in meanings)
        CaptureMeaning(
          {
            ...meaning.words,
            if (meaning.duty case final duty? when duty.isShift)
              for (var team = 1; team <= _teams; team++)
                if ('${duty.words.first}$team' case final word
                    when !taken.contains(word))
                  word,
            if (meaning.duty == CaptureDuty.off && !taken.contains('/')) '/',
          },
          duty: meaning.duty,
          typeId: meaning.typeId,
        ),
    ];
  }

  static const _teams = 4;

  @override
  bool operator ==(Object other) =>
      other is CaptureMeaning && other.duty == duty && other.typeId == typeId;

  @override
  int get hashCode => Object.hash(duty, typeId);
}

/// What a mark most likely stands for.
class CaptureGuess {
  const CaptureGuess(
    this.meaning,
    this.word, {
    required this.score,
    required this.isSure,
  });

  final CaptureMeaning meaning;

  /// The word it looks like.
  final String word;
  final double score;

  /// Whether nothing else looks nearly as much like it.
  final bool isSure;

  CaptureGuess unsure() =>
      CaptureGuess(meaning, word, score: score, isSure: false);
  CaptureGuess surely() =>
      CaptureGuess(meaning, word, score: score, isSure: true);
}

/// Tells marks by the words written in them.
class CaptureNames {
  const CaptureNames(this.glyphs, this.meanings, {this.isClear = false});

  final CaptureGlyphs glyphs;
  final List<CaptureMeaning> meanings;

  /// Whether the writing is as sharp as on a screen, so that two words for one
  /// duty, such as `D1` and `D2`, can be told from one that was misread.
  final bool isClear;

  CaptureGuess guess(CaptureShape shape) =>
      _guess(shape, {for (final meaning in meanings) meaning: meaning.words});

  CaptureGuess _guess(
    CaptureShape shape,
    Map<CaptureMeaning, Set<String>> words,
  ) {
    final guesses = sortedBy([
      for (final MapEntry(key: meaning, value: words) in words.entries)
        _best(meaning, words, shape),
    ], (guess) => -guess.$3);
    final (meaning, word, score) = guesses.first;
    return CaptureGuess(
      meaning,
      word,
      score: score,
      isSure: score > .74 && score - guesses[1].$3 > (isClear ? .03 : .045),
    );
  }

  (CaptureMeaning, String, double) _best(
    CaptureMeaning meaning,
    Set<String> words,
    CaptureShape shape,
  ) {
    var word = words.first;
    var score = glyphs.wordScore(shape, word);
    for (final other in words.skip(1)) {
      final own = glyphs.wordScore(shape, other);
      if (own <= score) continue;
      score = own;
      word = other;
    }
    return (meaning, word, score);
  }

  /// What the marks of a whole ward stand for, each with how many cells have
  /// it. All of them write a duty in the same way, so the other words for one
  /// that is known say nothing: no D is an O where days off are `off`.
  List<CaptureGuess?> ofRoster(List<(CaptureShape, int)> marks) {
    final guesses = ofMonth([for (final (shape, _) in marks) shape]);
    final all = marks.fold(0, (sum, mark) => sum + mark.$2);
    final known = <CaptureMeaning, Set<String>>{};
    for (final (i, guess) in guesses.indexed) {
      if (guess == null || !guess.isSure) continue;
      if (marks[i].$2 < math.max(4, all * .02)) continue;
      (known[guess.meaning] ??= {}).add(guess.word);
    }
    final inTeams = known.values.any((words) => words.any(isOfTeam));
    final words = {
      for (final meaning in meanings)
        meaning: switch (known[meaning]) {
          final own? => {...own, if (inTeams) ...meaning.words.where(isOfTeam)},
          null => meaning.words,
        },
    };
    bool isUsual(CaptureGuess guess) =>
        known[guess.meaning]?.contains(guess.word) ?? false;
    final own = [
      for (final (i, guess) in guesses.indexed)
        if (guess != null && guess.isSure && isUsual(guess))
          (marks[i].$1, guess),
    ];

    CaptureGuess settled(CaptureShape shape, CaptureGuess was) {
      if (was.isSure) return was;
      final guess = _guess(shape, words);
      // Nobody else writes it like that, so it may be another duty.
      if (known.containsKey(was.meaning) && !isUsual(was)) {
        return inTeams ? was : guess.unsure();
      }
      if (guess.meaning != was.meaning) return guess.unsure();
      return guess.isSure || !_isPrintedAs(guess, shape, own, words)
          ? guess
          : guess.surely();
    }

    // One blurred N among many is no M.
    bool isDoubtful(CaptureShape shape, CaptureGuess guess) =>
        !isUsual(guess) &&
        (guess.score < .8 ||
            known.entries.any(
              (entry) =>
                  entry.key != guess.meaning &&
                  entry.value.any(
                    (word) => glyphs.wordScore(shape, word) > guess.score - .12,
                  ),
            ));

    return [
      for (final (i, (shape, _)) in marks.indexed)
        switch (guesses[i]) {
          final was? => switch (settled(shape, was)) {
            final guess when isDoubtful(shape, guess) => guess.unsure(),
            final guess => guess,
          },
          null => null,
        },
    ];
  }

  /// Whether [shape], which [guess] is not sure of, is just as the ward's own
  /// signs for that are printed, and unlike all its others. Those are known to
  /// be in the same letters, only less blurred.
  bool _isPrintedAs(
    CaptureGuess guess,
    CaptureShape shape,
    List<(CaptureShape, CaptureGuess)> own,
    Map<CaptureMeaning, Set<String>> words,
  ) {
    if (guess.score < .74) return false;
    var (most, next) = (0.0, 0.0);
    for (final (other, its) in own) {
      final likeness = shape.likeness(other);
      if (its.meaning == guess.meaning) {
        most = math.max(most, likeness);
      } else {
        next = math.max(next, likeness);
      }
    }
    if (most < .95 || most - next < .08) return false;
    // An O that nobody knows yet would be as much like their D.
    return !words.entries.any(
      (entry) =>
          entry.key != guess.meaning &&
          entry.value.any(
            (word) =>
                glyphs.wordScore(shape, word) > guess.score - .1 &&
                glyphs.likeness(guess.word, word) > .85,
          ),
    );
  }

  /// Whether [word] has the number of a team behind the letter of a shift.
  static bool isOfTeam(String word) => _team.hasMatch(word);
  static final _team = RegExp(r'^[A-Z]\d$');

  /// What the marks of one month stand for. Two that look unlike and still
  /// read as the same duty cannot both be it: only the surer keeps the name.
  List<CaptureGuess?> ofMonth(List<CaptureShape?> shapes) {
    final guesses = [
      for (final shape in shapes) shape == null ? null : guess(shape),
    ];
    final first = <CaptureMeaning, int>{};
    final sure = [
      for (final (i, guess) in guesses.indexed)
        if (guess != null && guess.isSure) i,
    ];
    for (final i in sortedBy(sure, (i) => -guesses[i]!.score)) {
      final guess = guesses[i]!;
      final other = first.putIfAbsent(guess.meaning, () => i);
      if (other == i || shapes[i]!.likeness(shapes[other]!) > .86) continue;
      final isShort = guess.word.length < 2;
      final mayBeOther = isClear
          ? isShort && guess.score < .9
          : isShort || guess.score < .9 || guess.word == guesses[other]!.word;
      if (mayBeOther) guesses[i] = guess.unsure();
    }
    return guesses;
  }
}
