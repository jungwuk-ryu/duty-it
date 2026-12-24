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

  /// A number with what comes between its digits. A word, a comma, or the "~"
  /// of "02-200-0000~2" ends it.
  static final _number = RegExp(r'[\d+][^\p{L},/~∼～]*', unicode: true);

  /// The digits of the first number in [phone], as a dialer takes them, or
  /// null when there is none.
  static String? dialable(String phone) {
    for (final match in _number.allMatches(phone)) {
      final number = match[0]!.replaceAll(RegExp(r'[^0-9+]'), '');
      final digits = number.replaceAll('+', '');
      if (digits.length < 7 || digits.length > 15) continue;
      if (number.lastIndexOf('+') <= 0) return number;
    }
    return null;
  }

  /// Whether [phone] is a local number without its area code, which a mobile
  /// phone cannot reach. "1544-0000" needs none.
  static bool lacksAreaCode(String phone) =>
      RegExp(r'^(?!0|1[568])\d{7,8}$').hasMatch(dialable(phone) ?? '');
}
