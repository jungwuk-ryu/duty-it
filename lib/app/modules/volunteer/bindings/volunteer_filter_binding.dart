import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:get/get.dart';

class VolunteerFilterBinding extends Bindings {
  @override
  void dependencies() {
    Get.put<VolunteerFilterViewController>(VolunteerFilterViewController());
  }
}
