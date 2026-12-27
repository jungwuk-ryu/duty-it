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

/// What stands for a duty in the calendar somebody used until now.
sealed class DutySign {
  const DutySign();

  /// Whether it is the same one in another month.
  bool isSameAs(DutySign other);
}

/// A mark on a picture.
class DrawnSign extends DutySign {
  const DrawnSign(this.look);

  final MarkLook look;

  @override
  bool isSameAs(DutySign other) =>
      other is DrawnSign && look.isSameAs(other.look);
}

/// The title of an event.
class WrittenSign extends DutySign {
  const WrittenSign(this.title);

  final String title;

  @override
  bool isSameAs(DutySign other) =>
      other is WrittenSign && other.title.toUpperCase() == title.toUpperCase();
}

/// What somebody said a sign stands for: one of their duties, or none.
class SignAnswer {
  const SignAnswer.duty(String this.typeId);
  const SignAnswer.none() : typeId = null;

  /// Null for something that is no duty at all, such as a sticker.
  final String? typeId;

  @override
  bool operator ==(Object other) =>
      other is SignAnswer && other.typeId == typeId;

  @override
  int get hashCode => typeId.hashCode;
}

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

  /// What [sign] stood for the last time. Null for one never seen, or whose
  /// duty is not usable any more.
  SignAnswer? answerFor(
    DutySign sign, {
    required bool Function(String typeId) isUsable,
  }) {
    for (final (known, answer) in _signs.reversed) {
      if (!known.isSameAs(sign)) continue;
      final id = answer.typeId;
      return id == null || isUsable(id) ? answer : null;
    }
    return null;
  }

  KnownSigns learn(Iterable<(DutySign, SignAnswer)> answers) {
    final signs = [..._signs];
    for (final (sign, answer) in answers) {
      signs
        ..removeWhere((known) => known.$1.isSameAs(sign))
        ..add((sign, answer));
    }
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
