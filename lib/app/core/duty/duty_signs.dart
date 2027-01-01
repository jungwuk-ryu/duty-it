import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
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

/// The one of [types] a day without a sign gets, where those are days off.
String? dayOffAmong(Iterable<DutyType> types) {
  final usual = CaptureDuty.off.builtIn;
  return types.any((type) => type.id == usual)
      ? usual
      : types.where((type) => type.kind == DutyKind.off).firstOrNull?.id;
}

/// What stands for a duty in the calendar somebody used until now.
sealed class DutySign {
  const DutySign();

  /// How far it is from [other], if the two may be the same one in different
  /// months: null for two that are not. 0 is exactly the same.
  double? distanceTo(DutySign other);

  /// Whether it may be the same one in another month.
  bool isSameAs(DutySign other) => distanceTo(other) != null;
}

/// A mark on a picture.
class DrawnSign extends DutySign {
  const DrawnSign(this.look);

  final MarkLook look;

  @override
  double? distanceTo(DutySign other) =>
      other is DrawnSign ? look.distanceTo(other.look) : null;
}

/// The title of an event.
class WrittenSign extends DutySign {
  const WrittenSign(this.title);

  final String title;

  @override
  double? distanceTo(DutySign other) =>
      other is WrittenSign && other.title.toUpperCase() == title.toUpperCase()
      ? 0
      : null;
}

/// What somebody said a sign stands for: one of their duties, or none.
class SignAnswer {
  const SignAnswer.duty(String this.typeId);
  const SignAnswer.none() : typeId = null;

  /// Null for none of the duties.
  const SignAnswer.of(this.typeId);

  /// Null for something that is no duty at all, such as a sticker.
  final String? typeId;

  @override
  bool operator ==(Object other) =>
      other is SignAnswer && other.typeId == typeId;

  @override
  int get hashCode => typeId.hashCode;
}

/// A sign as it was found, and what it stands for as far as that is known.
class SeenSign {
  SeenSign(this.sign, {this.guess, this.count = 0});

  final DutySign sign;

  /// What it looks most like.
  CaptureGuess? guess;

  /// How many days have it.
  int count;

  /// What it stands for. Null as long as nobody knows.
  SignAnswer? get answer => _answer;
  SignAnswer? _answer;

  /// Whether that is known from another time.
  bool get isRemembered => _isRemembered;
  bool _isRemembered = false;

  /// Whether it explained itself.
  bool _isClear = false;

  /// Whether somebody has to explain it. One that is on a single day is
  /// settled with that day.
  bool get isAsked => !_isClear && count > 1;

  String? get typeId => _answer?.typeId;

  /// The duty it surely says.
  String? get _says =>
      guess != null && guess!.isSure ? guess!.meaning.typeId : null;

  /// The duty to offer first: what it looks like, if it does somewhat.
  String? get hint => switch (guess) {
    final guess? when guess.score > .62 => guess.meaning.typeId,
    _ => null,
  };

  /// How it is written, where that is known for sure.
  String? get word => switch (sign) {
    WrittenSign(:final title) => title,
    DrawnSign() => guess != null && guess!.isSure ? guess!.word : null,
  };

  /// Takes the word of a person for it.
  void settle(SignAnswer answer) {
    _answer = answer;
    _isRemembered = false;
  }
}

/// The place of an answer among those that are known, and how sure it is.
typedef _Recalled = ({
  int place,
  SignAnswer answer,
  double distance,
  bool isClose,
});

/// What a sign most likely stood for the last time.
///
/// It is exact where the sign looks just like then. Where it is doubtful, the
/// answer may be that of another one that looks nearly the same.
typedef KnownAnswer = ({SignAnswer answer, bool isExact, bool isDoubtful});

/// The signs of the calendar somebody moves in from, and what they stand for,
/// so that the next month asks nothing. A mark on a picture is kept as
/// measurements, never as a piece of it.
class KnownSigns {
  const KnownSigns([this._signs = const []]);

  /// Reads what was kept, leaving out what makes no sense.
  factory KnownSigns.fromValue(Object? value) => KnownSigns([
    if (value is List)
      for (final entry in value)
        if (entry is Map) ?_read(entry),
  ]);

  /// The latest last.
  final List<(DutySign, SignAnswer)> _signs;

  /// Nobody uses more, and the oldest are of a calendar long left.
  static const most = 60;

  int get length => _signs.length;

  /// Two pictures of the same mark are never quite the same.
  static const _exact = .01;

  /// What each of [signs] stood for the last time, no two of which are the
  /// same. Null for one never seen, or whose duty is not usable any more.
  List<KnownAnswer?> answersFor(
    List<DutySign> signs, {
    required bool Function(String typeId) isUsable,
  }) {
    final nearest = [for (final sign in signs) _nearest(sign)];
    // Each of them stands for one sign at most: the one most like it.
    bool isTaken(_Recalled own) => nearest.any(
      (other) =>
          other != null &&
          other.place == own.place &&
          other.distance < own.distance,
    );
    bool isGone(SignAnswer answer) =>
        answer.typeId != null && !isUsable(answer.typeId!);

    KnownAnswer? answerOf(_Recalled? own) {
      if (own == null || isGone(own.answer)) return null;
      final isExact = own.distance < _exact;
      return (
        answer: own.answer,
        isExact: isExact,
        isDoubtful: !isExact && (own.isClose || isTaken(own)),
      );
    }

    return [for (final own in nearest) answerOf(own)];
  }

  /// Has [signs], no two of which are the same, stand for what they did the
  /// last time, or for what they say. The others are left to be asked for.
  void explain(List<SeenSign> signs, {required Set<String> usable}) {
    final remembered = answersFor([
      for (final sign in signs) sign.sign,
    ], isUsable: usable.contains);
    for (final (index, sign) in signs.indexed) {
      if (remembered[index] case (
        :final answer,
        :final isExact,
        :final isDoubtful,
      )) {
        // Where it only looks nearly like then, it must not read as another.
        final reads = sign._says ?? sign.hint;
        final isLikely = reads == null
            ? !isDoubtful
            : reads == answer.typeId && (sign._says != null || !isDoubtful);
        if (isExact || isLikely) {
          sign
            .._answer = answer
            .._isRemembered = true;
        }
      } else if (sign._says case final typeId?) {
        sign._answer = SignAnswer.duty(typeId);
      }
      sign._isClear = sign._answer != null;
    }
  }

  /// The same for one sign.
  SignAnswer? answerFor(
    DutySign sign, {
    required bool Function(String typeId) isUsable,
  }) => answersFor([sign], isUsable: isUsable).single?.answer;

  /// The one [sign] looks most like, the latest of those that look the same.
  /// It is close if one with another answer looks nearly as much like it.
  _Recalled? _nearest(DutySign sign) {
    (int, double)? nearest;
    for (final (place, (known, _)) in _signs.indexed) {
      final distance = known.distanceTo(sign);
      if (distance == null) continue;
      if (nearest == null || distance <= nearest.$2) {
        nearest = (place, distance);
      }
    }
    if (nearest == null) return null;
    final (place, distance) = nearest;
    final answer = _signs[place].$2;
    return (
      place: place,
      answer: answer,
      distance: distance,
      isClose: _signs.any((other) {
        if (other.$2 == answer) return false;
        final its = other.$1.distanceTo(sign);
        return its != null && its < distance * 2;
      }),
    );
  }

  /// Remembers [answers] to signs no two of which are the same, and forgets
  /// what these stood for before.
  KnownSigns learn(Iterable<(DutySign, SignAnswer)> answers) {
    final learned = [...answers];
    bool isReplaced((DutySign, SignAnswer) known) => learned.any((own) {
      final distance = own.$1.distanceTo(known.$1);
      if (distance == null) return false;
      return distance < _exact || own.$2 == known.$2;
    });
    final signs = [
      for (final known in _signs)
        if (!isReplaced(known)) known,
      ...learned,
    ];
    return KnownSigns(signs.sublist(math.max(0, signs.length - most)));
  }

  List<Map<String, dynamic>> toValue() => [
    for (final (sign, answer) in _signs)
      {
        'typeId': answer.typeId,
        ...switch (sign) {
          WrittenSign(:final title) => {'title': title},
          DrawnSign(:final look) => {
            'kind': look.kind.name,
            'color': _colorValue(look.color),
            if (look.ink case final ink?) 'ink': _colorValue(ink),
            if (look.shape case final shape?) ...{
              'aspect': shape.aspect,
              'shape': _packed(shape.values),
            },
          },
        },
      },
  ];

  static (DutySign, SignAnswer)? _read(Map entry) {
    final sign = _readSign(entry);
    if (sign == null) return null;
    final typeId = entry['typeId'];
    return (
      sign,
      typeId is String ? SignAnswer.duty(typeId) : const SignAnswer.none(),
    );
  }

  static DutySign? _readSign(Map entry) {
    if (entry['title'] case final String title) return WrittenSign(title);
    final kind = MarkKind.values.asNameMap()[entry['kind']];
    final color = _readColor(entry['color']);
    if (kind == null || color == null) return null;
    CaptureShape? shape;
    if (entry case {'aspect': final num aspect, 'shape': final String packed}) {
      final values = _unpacked(packed);
      if (values == null) return null;
      shape = CaptureShape(values, aspect.toDouble());
    }
    return DrawnSign(
      MarkLook(
        kind: kind,
        color: color,
        shape: shape,
        ink: _readColor(entry['ink']),
      ),
    );
  }

  static List<int> _colorValue(CaptureColor color) => [
    color.red.round(),
    color.green.round(),
    color.blue.round(),
  ];

  static CaptureColor? _readColor(Object? value) => switch (value) {
    [final num red, final num green, final num blue] => CaptureColor(
      red.toDouble(),
      green.toDouble(),
      blue.toDouble(),
    ),
    _ => null,
  };

  /// A byte for each place is more than the eye could tell.
  static String _packed(Float32List values) {
    final most = values.fold(0.0, (most, value) => math.max(most, value.abs()));
    if (most == 0) return base64Encode(Uint8List(values.length));
    return base64Encode(
      Int8List.fromList([
        for (final value in values) (value / most * 127).round(),
      ]).buffer.asUint8List(),
    );
  }

  static Float32List? _unpacked(String packed) {
    final Uint8List bytes;
    try {
      bytes = base64Decode(packed);
    } on FormatException {
      return null;
    }
    if (bytes.length != CaptureShape.length) return null;
    final values = Int8List.sublistView(bytes);
    return normalized(
      Float32List.fromList([for (final value in values) value.toDouble()]),
    );
  }
}
