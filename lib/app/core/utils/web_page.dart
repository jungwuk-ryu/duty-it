import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// Opens a web page of the service, as its terms or its status.
abstract final class WebPage {
  static Future<void> open(String url) async {
    try {
      if (await launchUrlString(url)) return;
    } catch (_) {
      // Told below.
    }
    AppUtils.showSnackBar('페이지를 열 수 없어요. 잠시 후 다시 시도해 주세요');
  }
}
