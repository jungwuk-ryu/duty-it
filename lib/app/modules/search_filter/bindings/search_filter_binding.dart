import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:get/get.dart';

class SearchFilterBinding extends Bindings {
  @override
  void dependencies() {
    Get.put<SearchFilterViewController>(SearchFilterViewController());
  }
}
