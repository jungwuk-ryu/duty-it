import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/push_token_service.dart';
import 'package:get/get.dart';

import '../controllers/splash_view_controller.dart';

class SplashBinding extends Bindings {
  @override
  void dependencies() {
    EventDeepLinkService.ensureRegistered();
    if (!Get.isRegistered<AuthService>()) {
      Get.put(AuthService(), permanent: true);
    }
    final api = Get.put(ApiClient(), permanent: true);
    if (!Get.isRegistered<PushTokenService>()) {
      try {
        Get.put(PushTokenService.firebase(api), permanent: true);
      } catch (error, stack) {
        reportError(error, stack);
      }
    }
    Get.put<SplashViewController>(SplashViewController());
  }
}
