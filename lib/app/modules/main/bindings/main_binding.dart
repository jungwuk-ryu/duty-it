import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_prompt_sheets.dart';
import 'package:duty_it/app/modules/plans/controllers/upcoming_events_controller.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_phone_calendar.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/duty/holiday_list_service.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:duty_it/app/services/event/app_event_service.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/in_app_review_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:get/get.dart';

import '../controllers/main_view_controller.dart';

class MainBinding extends Bindings {
  @override
  void dependencies() {
    if (!Get.isRegistered<EventSubscriptionPromptService>()) {
      Get.put(
        EventSubscriptionPromptService.firebase(Get.find<ApiClient>()),
        permanent: true,
      );
    }
    Get.put<AppEventService>(AppEventService());
    Get.put<InAppReviewService>(InAppReviewService());
    // Before the filter, which keeps only the types it lists.
    EventTypeCatalogService.ensureRegistered();
    Get.put<SearchFilterService>(SearchFilterService());
    Get.put<JobFilterService>(JobFilterService());
    Get.put<VolunteerFilterService>(VolunteerFilterService());
    Get.put<AppSettingsService>(AppSettingsService());
    Get.put<NearbyLocationService>(NearbyLocationService());
    Get.put<NearbyPrompts>(const NearbyPromptSheets());
    // Before the tabs, whose bar shows the way into the assistant.
    AssistantService.ensureRegistered();
    // Before the tabs too, which a nurse's roster comes first of.
    final duty = Get.put<DutyStore>(DutyStore());
    FirstStart.current?.follow(duty);
    final pictures = Get.put<PrivatePictures>(PrivatePictures.firebase());
    final sync = Get.put<DutySyncService>(
      DutySyncService.firebase(duty, sendPicture: pictures.send),
    );
    Get.put<FriendService>(FriendService.firebase(duty));
    Get.put<WakeHelp>(WakeHelp.firebase(duty));
    Get.put<CandidacyBook>(CandidacyBook.firebase(duty));
    Get.put<PlanBook>(PlanBook(box: duty.box));
    final plus = Get.put<PlusService>(PlusService.firebase());
    Get.put<PlusPurchases>(PlusPurchases.ofThisPhone(plus));
    Get.put<DecorBook>(DecorBook(store: duty, pictures: pictures));
    final diary = Get.put<DiaryBook>(DiaryBook(store: duty));
    Get.put<DiaryLock>(DiaryLock(book: diary));
    Get.put<DiaryVault>(DiaryVault.firebase(diary));
    Get.put<HolidayListService>(HolidayListService());
    Get.put<DutyPhoneCalendar>(DutyPhoneCalendar(store: duty));
    if (WakeKeeper.isBuiltIn) {
      final keeper = Get.put<WakeKeeper>(WakeKeeper(store: duty));
      Get.put<WakeReporter>(
        WakeReporter.firebase(store: duty, keeper: keeper, sync: sync),
      );
    }
    Get.put<DutySpaceController>(DutySpaceController());
    Get.put<DecorController>(DecorController());
    Get.put<CalendarGuide>(CalendarGuide());
    Get.put<MainViewController>(MainViewController());
    Get.put<VolunteerFeedController>(VolunteerFeedController());
    Get.put<HomeViewController>(HomeViewController());
    Get.put<JobViewController>(JobViewController());
    Get.put<NewNurseJobsController>(NewNurseJobsController());
    Get.put<UpcomingEventsController>(UpcomingEventsController());
    Get.put<BookmarkViewController>(BookmarkViewController());
    Get.put<CalendarViewController>(CalendarViewController());
    Get.lazyPut(() => CalendarService());
  }
}
