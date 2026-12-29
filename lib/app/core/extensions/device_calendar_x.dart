import 'dart:ui';

import 'package:device_calendar_plus/device_calendar_plus.dart';

extension DeviceCalendarX on Calendar {
  /// The color the phone draws it in, null where it does not tell.
  Color? get color {
    final hex = colorHex?.replaceFirst('#', '');
    final value = hex == null ? null : int.tryParse(hex, radix: 16);
    return value == null ? null : Color(0xFF000000 | value);
  }
}
