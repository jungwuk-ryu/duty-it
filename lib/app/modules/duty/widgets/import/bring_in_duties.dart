import 'dart:async';

import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:get/get.dart';

/// Opens the page that brings in the duties of [source], and shows them in the
/// calendar afterwards. Without it, it goes on where [resumed] was left, or
/// takes captures.
Future<void> bringInDuties({ImportSource? source, ImportDraft? resumed}) async {
  final visit = ImportVisit(source: source, resumed: resumed);
  await Get.toNamed<void>(Routes.DUTY_IMPORT, arguments: visit);
  if (visit.result case final result?) {
    // Something may have been learnt about the titles of the phone's calendar.
    unawaited(Get.find<DutySpaceController>().recallSigns());
    _show(result);
  } else if (visit.left case final left?) {
    AppUtils.showSnackBar(
      left.import.source == ImportSource.phone
          ? '찾은 근무를 아직 옮기지 않았어요'
          : '읽은 근무를 아직 옮기지 않았어요',
      duration: const Duration(seconds: 5),
      mainButton: SnackAction(
        label: '이어하기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(bringInDuties(resumed: left));
        },
      ),
    );
  }
}

void _show(ImportResult result) {
  final store = Get.find<DutyStore>();
  MainViewController.showTab(MainViewController.calendar);
  Get.find<CalendarViewController>().showMonth(result.month);
  AppUtils.showSnackBar(
    [
      '${result.before.length}칸을 옮겼어요',
      if (result.left > 0) '빈칸 ${result.left}개',
    ].join(' · '),
    duration: const Duration(seconds: 5),
    mainButton: SnackAction(
      label: '되돌리기',
      onTap: () {
        if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
        store.setDuties(result.before);
        AppUtils.showSnackBar('옮기기 전으로 되돌렸어요');
      },
    ),
  );
}
