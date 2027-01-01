import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:get/get.dart';

/// Opens the page that makes an item of a photo. Returns the ID of the one
/// that was made there; null for none.
Future<String?> makeOwnItem() async {
  final visit = OwnItemVisit();
  await Get.toNamed<void>(Routes.OWN_ITEM, arguments: visit);
  return visit.made;
}

/// Makes an item of a photo, and goes on decorating the calendar with it.
Future<void> makeItemForCalendar() async {
  if (await makeOwnItem() case final id?) {
    DecorController.current?.takeOwnItem(id);
  }
}
