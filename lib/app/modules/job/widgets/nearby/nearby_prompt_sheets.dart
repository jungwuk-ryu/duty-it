import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_access_sheet.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_consent_sheet.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:get/get.dart';

/// The job list's questions about location, as sheets and snack bars.
class NearbyPromptSheets implements NearbyPrompts {
  const NearbyPromptSheets();

  @override
  Future<bool> askConsent() => NearbyConsentSheet.show();

  @override
  Future<bool> explain(NearbyLocateFailure reason) async {
    final service = Get.find<NearbyLocationService>();
    switch (reason) {
      case NearbyLocateFailure.serviceOff:
        return await NearbyAccessSheet.show(NearbyAccessFix.locationService) &&
            await service.openLocationSettings();
      case NearbyLocateFailure.deniedForever:
        return await NearbyAccessSheet.show(NearbyAccessFix.appPermission) &&
            await service.openAppSettings();
      // The person just said no to the system; one quiet line is enough.
      case NearbyLocateFailure.denied:
        AppUtils.showSnackBar('위치 접근을 허용하면 내 주변 공고를 볼 수 있어요');
      case NearbyLocateFailure.outsideKorea:
        AppUtils.showSnackBar('내 주변 공고는 국내에서만 볼 수 있어요');
      case NearbyLocateFailure.unavailable:
        AppUtils.showSnackBar('현재 위치를 찾지 못했어요. 잠시 후 다시 시도해 주세요');
    }
    return false;
  }
}
