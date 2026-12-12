import 'package:duty_it/app/modules/company/controllers/company_search_controller.dart';
import 'package:get/get.dart';

class CompanySearchBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<CompanySearchController>(() => CompanySearchController());
  }
}
