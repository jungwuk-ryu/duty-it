import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:get/get.dart';

/// Opens the page that makes an item of a photo, and goes on decorating with
/// what was made there.
Future<void> makeOwnItem() async {
  final visit = OwnItemVisit();
  await Get.toNamed<void>(Routes.OWN_ITEM, arguments: visit);
  if (visit.made case final id?) DecorController.current?.takeOwnItem(id);
}
