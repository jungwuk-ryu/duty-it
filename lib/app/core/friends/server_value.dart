import 'package:duty_it/app/core/utils/app_utils.dart';

/// Reads and writes what every answer about friends and wards is made of.
abstract final class ServerValue {
  static DateTime day(Object? iso) =>
      DateTime.parse('${iso as String}T00:00:00Z');

  /// The first day of a month written as `2026-12`.
  static DateTime month(Object? iso) => day('${iso as String}-01');

  static String writeMonth(DateTime month) =>
      AppUtils.formatIsoDate(month).substring(0, 7);

  /// Korea's wall clock, which the server writes without an offset, in the UTC
  /// fields every time of the duty space is kept in.
  static DateTime time(Object? iso) => DateTime.parse('${iso as String}Z');

  static String writeTime(DateTime time) =>
      time.toIso8601String().replaceFirst('Z', '');

  static List<T> list<T>(
    Object? raw,
    T Function(Map<String, dynamic> value) read,
  ) => [
    for (final item in (raw as List).cast<Map<String, dynamic>>()) read(item),
  ];
}
