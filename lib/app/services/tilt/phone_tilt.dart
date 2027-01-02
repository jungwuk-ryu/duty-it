import 'dart:typed_data';

import 'package:flutter/services.dart';

/// How the phone is held: where the earth pulls what would lie on its screen.
abstract final class PhoneTilt {
  static const channel = EventChannel('com.dutyit.app/tilt');

  /// To the right and down the screen, one being all of the pull there is. A
  /// phone that is shaken pulls harder. The sensor runs for as long as anyone
  /// listens; a phone without one says nothing.
  ///
  /// There is one channel, so all listen to this one stream.
  static final Stream<Offset> changes = channel.receiveBroadcastStream().map(
    (pull) => switch (pull) {
      final Float64List pull => Offset(pull[0], pull[1]),
      _ => const Offset(0, 1),
    },
  );
}
