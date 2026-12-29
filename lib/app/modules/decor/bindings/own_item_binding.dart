import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:get/get.dart';

class OwnItemBinding extends Bindings {
  @override
  void dependencies() {
    final visit = Get.arguments;
    Get.put<OwnItemController>(
      OwnItemController(visit: visit is OwnItemVisit ? visit : OwnItemVisit()),
    );
  }
}
