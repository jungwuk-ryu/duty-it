import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/upload_visit.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_invite_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:get/get.dart';

/// Opens the page that puts a roster of the ward in from a photo, most likely
/// that of [month], and shows it afterwards. It goes on with what was read
/// before where the last visit [left] something.
Future<void> uploadWardRoster(DateTime month, {UploadDraft? left}) async {
  final visit = UploadVisit(month, resumed: left);
  await Get.toNamed<void>(Routes.WARD_UPLOAD, arguments: visit);
  if (visit.uploaded case final month?) {
    _show(month);
  } else if (visit.left case final left?) {
    AppUtils.showSnackBar(
      '읽은 근무표를 아직 올리지 않았어요',
      duration: const Duration(seconds: 5),
      mainButton: SnackAction(
        label: '이어하기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(uploadWardRoster(visit.month, left: left));
        },
      ),
    );
  }
}

void _show(DateTime month) {
  final space = Get.find<DutySpaceController>();
  final today = AppUtils.calendarDay(space.readNow());
  space.friends.wardMonth.value = month == DateTime.utc(today.year, today.month)
      ? null
      : month;
  final ward = Get.find<FriendService>().ward.ward;
  final isAlone = (ward?.members.length ?? 0) == 1;
  AppUtils.showSnackBar(
    '${month.month}월 근무표를 올렸어요',
    duration: Duration(seconds: isAlone ? 5 : 2),
    // It is of use to others only once they are here.
    mainButton: !isAlone
        ? null
        : SnackAction(
            label: '초대하기',
            onTap: () {
              if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
              if (Get.context case final context?) {
                unawaited(WardInviteSheet.show(context));
              }
            },
          ),
  );
}
