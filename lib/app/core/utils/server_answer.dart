import 'package:duty_it/app/core/utils/server_value.dart';

/// Ways to read a whole answer of the server, for `ApiClient.ask`.
abstract final class ServerAnswer {
  static T Function(Object? answer) one<T>(
    T Function(Map<String, dynamic> value) read,
  ) =>
      (answer) => read(answer as Map<String, dynamic>);

  static List<T> Function(Object? answer) many<T>(
    T Function(Map<String, dynamic> value) read,
  ) =>
      (answer) => ServerValue.list(answer, read);

  /// Any answer but an empty one is not from the server that did what it was
  /// asked to.
  static bool none(Object? answer) =>
      answer == null || (throw const FormatException('Expected nothing'));
}
