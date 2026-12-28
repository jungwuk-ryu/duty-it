import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/models/upload_visit.dart';
import 'package:get/get.dart';

class WardUploadBinding extends Bindings {
  @override
  void dependencies() {
    final visit = Get.arguments;
    Get.put<WardUploadController>(
      WardUploadController(
        visit: visit is UploadVisit ? visit : UploadVisit(DateTime.now()),
      ),
    );
  }
}
