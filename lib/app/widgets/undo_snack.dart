import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:get/get.dart';

/// Says what was [done], with the way back for as long as [undo] has one.
void showUndoSnack(String done, UndoWindow undo) => AppUtils.showSnackBar(
  done,
  duration: UndoWindow.time,
  mainButton: SnackAction(
    label: '되돌리기',
    onTap: () {
      if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
      undo.undo();
    },
  ),
);
