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

  /// The digits of [phone] a dialer takes, or null when it is no number.
  static String? dialable(String phone) {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final digits = number.replaceAll('+', '');
    if (digits.length < 7 || digits.length > 15) return null;
    if (number.lastIndexOf('+') > 0) return null;
    return number;
  }
}
