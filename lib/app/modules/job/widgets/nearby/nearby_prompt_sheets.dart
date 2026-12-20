import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_consent_sheet.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The job list's questions about location, as sheets and dialogs.
class NearbyPromptSheets implements NearbyPrompts {
  const NearbyPromptSheets();

  @override
  Future<bool> askConsent() => NearbyConsentSheet.show();

  @override
  Future<bool> explain(NearbyLocateFailure reason) async {
    final service = Get.find<NearbyLocationService>();
    switch (reason) {
      case NearbyLocateFailure.serviceOff:
        return await _askToOpenSettings(
              title: '위치 서비스가 꺼져 있어요',
              content: '기기 설정에서 위치 서비스를 켜면 내 주변 공고를 볼 수 있어요.',
            ) &&
            await service.openLocationSettings();
      case NearbyLocateFailure.deniedForever:
        return await _askToOpenSettings(
              title: '위치 접근을 허용해 주세요',
              content: '설정의 듀잇 > 위치에서 ‘앱을 사용하는 동안’을 고르면 내 주변 공고를 볼 수 있어요.',
            ) &&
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

  Future<bool> _askToOpenSettings({
    required String title,
    required String content,
  }) async {
    final context = Get.context;
    if (context == null) return false;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('닫기'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('설정 열기'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
