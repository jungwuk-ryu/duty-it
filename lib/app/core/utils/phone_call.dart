import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:url_launcher/url_launcher.dart';

/// Calls a number a page shows, as it was typed there.
abstract final class PhoneCall {
  static Future<void> to(String phone) async {
    final number = dialable(phone);
    if (number == null) {
      AppUtils.showSnackBar('전화를 걸 수 없는 번호예요.');
      return;
    }
    try {
      if (!await launchUrl(Uri(scheme: 'tel', path: number))) {
        AppUtils.showSnackBar('전화를 걸 수 없어요.');
      }
    } catch (_) {
      AppUtils.showSnackBar('전화를 걸 수 없어요.');
    }
  }

  /// What ends a number: a word, a comma, its line, or the "~" of
  /// "02-200-0000~2".
  static const _end = r'\p{L},/~∼～\r\n';
  static const _gap = '[^\\d+$_end]{0,4}';

  /// A Korean number, whose groups of digits tell where it ends: what follows
  /// may be the "(123)" of an extension, or the hours to call.
  static final _korean = RegExp(
    '(?<!\\d|\\+[^$_end]*)'
    '(?:(?:\\+82$_gap|0)[1-9]\\d{0,2}$_gap\\d{3,4}|[1-9]\\d{2,3})'
    '$_gap\\d{4}(?!\\d)',
    unicode: true,
  );

  /// Any other number, with what comes between its digits.
  static final _number = RegExp('[\\d+][^$_end]*', unicode: true);

  /// The digits of the first number in [phone], as a dialer takes them, or
  /// null when there is none.
  static String? dialable(String phone) {
    final korean = _korean.firstMatch(phone);
    for (final match in korean != null ? [korean] : _number.allMatches(phone)) {
      final number = match[0]!.replaceAll(RegExp(r'[^0-9+]'), '');
      final digits = number.replaceAll('+', '');
      if (digits.length < 7 || digits.length > 15) continue;
      if (number.lastIndexOf('+') <= 0) return number;
    }
    return null;
  }

  static final _groups = [
    RegExp(r'^(02|050\d|0\d{2})(\d{3,4})(\d{4})$'),
    RegExp(r'^(1\d{3})(\d{4})$'),
  ];

  /// [phone] in the groups Korean numbers are read in, where it is typed
  /// without any.
  static String grouped(String phone) {
    final written = phone.trim();
    for (final groups in _groups) {
      if (groups.firstMatch(written) case final match?) {
        return [for (var i = 1; i <= match.groupCount; i++) match[i]].join('-');
      }
    }
    return written;
  }

  /// Whether [phone] is a local number without its area code, which a mobile
  /// phone cannot reach. "1544-0000" needs none.
  static bool lacksAreaCode(String phone) =>
      RegExp(r'^(?!0|1[568])\d{7,8}$').hasMatch(dialable(phone) ?? '');
}
