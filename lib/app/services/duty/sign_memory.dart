import 'dart:async';

import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/storage/local_box.dart';

/// Keeps what the signs of the calendar somebody moves in from stand for, on
/// this phone alone. It has a box of its own: a box is written whole each
/// time, and the roster's is written with every duty.
class SignMemory {
  const SignMemory();

  static const boxName = 'dutySigns';
  static const _key = 'signs';

  Future<KnownSigns> recall() async {
    await LocalBox.init(boxName);
    return _known;
  }

  KnownSigns get _known =>
      KnownSigns.fromValue(LocalBox(boxName).read<Object>(_key));

  void learn(Iterable<(DutySign, SignAnswer)> lessons) => unawaited(
    LocalBox(boxName)
        .write(_key, _known.learn(lessons).toValue())
        .catchError((_) {}),
  );
}
