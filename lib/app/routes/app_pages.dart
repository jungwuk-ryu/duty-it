import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:get/get.dart';

import '../modules/account/bindings/account_binding.dart';
import '../modules/account/views/account_view.dart';
import '../modules/assistant/views/assistant_memory_view.dart';
import '../modules/assistant/views/assistant_view.dart';
import '../modules/company/bindings/company_search_binding.dart';
import '../modules/company/views/company_search_view.dart';
import '../modules/decor/bindings/own_item_binding.dart';
import '../modules/decor/views/own_item_view.dart';
import '../modules/duty/bindings/duty_import_binding.dart';
import '../modules/duty/bindings/ward_upload_binding.dart';
import '../modules/duty/views/duty_import_view.dart';
import '../modules/duty/views/friend_list_view.dart';
import '../modules/duty/views/ward_upload_view.dart';
import '../modules/home_widget/views/home_widget_settings_view.dart';
import '../modules/job/bindings/job_filter_binding.dart';
import '../modules/job/views/job_detail_view.dart';
import '../modules/job/views/job_filter_view.dart';
import '../modules/login/bindings/login_binding.dart';
import '../modules/login/views/login_view.dart';
import '../modules/main/bindings/main_binding.dart';
import '../modules/main/views/main_view.dart';
import '../modules/notifications/bindings/notifications_binding.dart';
import '../modules/notifications/views/notifications_view.dart';
import '../modules/search_filter/bindings/search_filter_binding.dart';
import '../modules/search_filter/views/search_filter_view.dart';
import '../modules/settings/bindings/settings_binding.dart';
import '../modules/settings/bindings/notification_filter_binding.dart';
import '../modules/settings/bindings/notification_settings_binding.dart';
import '../modules/settings/views/notification_filter_view.dart';
import '../modules/settings/views/notification_settings_view.dart';
import '../modules/settings/views/settings_view.dart';
import '../modules/splash/bindings/splash_binding.dart';
import '../modules/splash/views/splash_view.dart';
import '../modules/volunteer/bindings/volunteer_filter_binding.dart';
import '../modules/volunteer/views/volunteer_detail_view.dart';
import '../modules/volunteer/views/volunteer_filter_view.dart';
import '../modules/volunteer/views/volunteer_organization_view.dart';

part 'app_routes.dart';

class AppPages {
  AppPages._();

  // ignore: constant_identifier_names
  static const INITIAL = Routes.SPLASH;

  static final routes = [
    GetPage(
      name: _Paths.LOGIN,
      page: () => const LoginView(),
      binding: LoginBinding(),
      // Login grows out of the control that asked for it and flows back
      // into it, so the screen below stays where it was.
      customTransition: FluidRouteTransition(),
      transitionDuration: FluidRouteTransition.duration,
      showCupertinoParallax: false,
      // Keeps the screen below laid out, so closing does not wait a frame on
      // rebuilding it and lose the start of the motion.
      opaque: false,
    ),
    GetPage(
      name: _Paths.SPLASH,
      page: () => const SplashView(),
      binding: SplashBinding(),
    ),
    GetPage(
      name: _Paths.MAIN,
      page: () => MainView(),
      binding: MainBinding(),
      children: [
        GetPage(
          name: _Paths.ACCOUNT,
          page: () => const AccountView(),
          binding: AccountBinding(),
        ),
        GetPage(
          name: _Paths.SEARCH_FILTER,
          page: () => const SearchFilterView(),
          binding: SearchFilterBinding(),
        ),
        GetPage(
          name: _Paths.JOB_FILTER,
          page: () => const JobFilterView(),
          binding: JobFilterBinding(),
        ),
        GetPage(name: _Paths.JOB_DETAIL, page: () => const JobDetailView()),
        GetPage(
          name: _Paths.DUTY_IMPORT,
          page: () => const DutyImportView(),
          binding: DutyImportBinding(),
        ),
        GetPage(
          name: _Paths.WARD_UPLOAD,
          page: () => const WardUploadView(),
          binding: WardUploadBinding(),
        ),
        GetPage(
          name: _Paths.OWN_ITEM,
          page: () => const OwnItemView(),
          binding: OwnItemBinding(),
        ),
        GetPage(name: _Paths.FRIENDS, page: () => const FriendListView()),
        GetPage(
          name: _Paths.VOLUNTEER_FILTER,
          page: () => const VolunteerFilterView(),
          binding: VolunteerFilterBinding(),
        ),
        GetPage(
          name: _Paths.VOLUNTEER_DETAIL,
          page: () => const VolunteerDetailView(),
        ),
        GetPage(
          name: _Paths.VOLUNTEER_ORGANIZATION,
          page: () => const VolunteerOrganizationView(),
        ),
        GetPage(
          name: _Paths.SETTINGS,
          page: () => const SettingsView(),
          binding: SettingsBinding(),
        ),
        GetPage(
          name: _Paths.NOTIFICATION_SETTINGS,
          page: () => const NotificationSettingsView(),
          binding: NotificationSettingsBinding(),
        ),
        GetPage(
          name: _Paths.NOTIFICATION_FILTER,
          page: () => const NotificationFilterView(),
          binding: NotificationFilterBinding(),
        ),
        GetPage(
          name: _Paths.HOME_WIDGETS,
          page: () => const HomeWidgetSettingsView(),
        ),
      ],
    ),
    GetPage(
      name: _Paths.ASSISTANT,
      page: () => const AssistantView(),
      // The chat grows out of the button that opened it, over the blurred
      // screen it was opened from, and flows back into it.
      customTransition: FluidRouteTransition(),
      transitionDuration: FluidRouteTransition.duration,
      showCupertinoParallax: false,
      opaque: false,
    ),
    GetPage(
      name: _Paths.ASSISTANT_MEMORY,
      page: () => const AssistantMemoryView(),
    ),
    GetPage(
      name: _Paths.NOTIFICATIONS,
      page: () => const NotificationsView(),
      binding: NotificationsBinding(),
    ),
    GetPage(
      name: _Paths.COMPANIES,
      page: () => const CompanySearchView(),
      binding: CompanySearchBinding(),
    ),
  ];
}
