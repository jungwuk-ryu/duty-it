import 'package:duty_it/app/core/models/host.dart';

extension HostX on Host {
  /// The organizer's name, or null where the server names none, for which the
  /// model holds a "?".
  String? get knownName {
    final trimmed = name.trim();
    return trimmed.isEmpty || trimmed == '?' ? null : trimmed;
  }
}
