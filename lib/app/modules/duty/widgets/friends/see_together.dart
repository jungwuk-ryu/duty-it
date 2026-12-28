import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathering_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:get/get.dart';

/// Shows friends and the ward, on [scope] if one is given.
///
/// They have their page beside the roster, and coming here by a link does not
/// decide that somebody is a nurse: they say so first. Whoever waits for their
/// first day has their friends under the calendar until then.
Future<void> seeTogether({FriendScope? scope}) async {
  DutyRole? role() => Get.find<DutyStore>().settings.value.role;
  final isAboutWard = scope?.isWard ?? false;
  if (scope != null) Get.find<DutySpaceController>().friends.open(scope);
  if (role() != DutyRole.nurse && (role() != DutyRole.waiting || isAboutWard)) {
    await DutyRoleSheet.show(Get.context!);
  }
  switch (role()) {
    case DutyRole.nurse:
      MainViewController.showTab(MainViewController.dutyFriends);
    case DutyRole.waiting when !isAboutWard:
      MainViewController.showTab(MainViewController.calendar);
      final book = FriendService.current?.book.value;
      if (scope?.groupId case final id? when book?.group(id) != null) {
        await GatheringSheet.show(Get.context!, id);
      }
    case _:
      break;
  }
}
