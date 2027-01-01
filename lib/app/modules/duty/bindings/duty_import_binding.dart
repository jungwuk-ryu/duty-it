import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:get/get.dart';

class DutyImportBinding extends Bindings {
  @override
  void dependencies() {
    final visit = Get.arguments;
    Get.put<DutyImportController>(
      DutyImportController(visit: visit is ImportVisit ? visit : null),
    );
  }
}
