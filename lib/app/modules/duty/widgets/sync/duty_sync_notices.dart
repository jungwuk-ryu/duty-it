import 'dart:async';

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_merge_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:get/get.dart';

/// Long enough to read about a day and to take it back.
const _reading = Duration(seconds: 5);

/// Puts [news] about saving in a line at the bottom of the screen.
void showDutySyncNews(DutySyncNews news) {
  switch (news) {
    case DutyTwoRosters():
      final met = DutySyncService.current?.meeting.value;
      if (met == null) return;
      AppUtils.showSnackBar(
        met.wasElsewhere ? '이 기기에 ${DutySyncWords.met(met)}' : '계정에도 근무표가 있어요',
        duration: _reading,
        mainButton: _action(met.wasElsewhere ? '고르기' : '합치기', () {
          if (Get.context case final context?) {
            unawaited(DutyMergeSheet.show(context));
          }
        }),
      );
    case DutyRosterArrived():
      AppUtils.showSnackBar('계정에 저장해 둔 근무표를 가져왔어요');
    case DutyEditsOverruled(:final edits):
      _showOverruled(edits);
    case DutyReconnected(:final sent):
      // Elsewhere nobody was told that the connection was lost.
      if (!Get.find<MainViewController>().isInDutySpace) return;
      AppUtils.showSnackBar(
        sent > 0 ? '연결됐어요 · 기다리던 $sent개를 보냈어요' : '다시 연결됐어요',
      );
  }
}

SnackAction _action(String label, void Function() onTap) => SnackAction(
  label: label,
  onTap: () {
    if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
    onTap();
  },
);

/// Days are what someone would look for and find changed. The rest follows the
/// last change without a word.
void _showOverruled(List<DutyOverruled> edits) {
  final days = {
    for (final edit in edits)
      if (edit.collection == DutyCollection.days)
        DateTime.parse('${edit.key}T00:00:00Z'): edit.mine,
  };
  if (days.isEmpty) return;
  final dates = days.keys.toList()..sort();
  final devices = {for (final edit in edits) edit.deviceName};
  final device = devices.length == 1 ? devices.first : null;
  AppUtils.showSnackBar(
    '${DutyWords.datesList(dates)}은 나중에 고친 ${device ?? '다른 기기'} 것으로 맞췄어요',
    duration: _reading,
    mainButton: _action('되돌리기', () => Get.find<DutyStore>().putBackDays(days)),
  );
}
