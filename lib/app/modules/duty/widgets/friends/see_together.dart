import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:get/get.dart';

/// Shows the page of friends and the ward, on [scope] if one is given.
///
/// It is beside the roster, and coming here by a link does not decide that
/// somebody is a nurse: they say so first.
Future<void> seeTogether({FriendScope? scope}) async {
  bool isNurse() => Get.find<DutyStore>().settings.value.role == DutyRole.nurse;
  if (scope != null) Get.find<DutySpaceController>().friends.open(scope);
  if (!isNurse()) await DutyRoleSheet.show(Get.context!);
  if (isNurse()) MainViewController.showTab(MainViewController.dutyFriends);
}
