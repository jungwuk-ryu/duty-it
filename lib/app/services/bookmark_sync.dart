import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/company/controllers/company_detail_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/plans/controllers/upcoming_events_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_detail_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_organization_controller.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:get/get.dart';

/// Each list keeps its own copy of a posting, and the bookmark API toggles.
/// A confirmed result must reach every copy, or a stale icon toggles the
/// server the opposite way from what the user sees. Siri keeps copies too,
/// unless the change came from Siri, and so do the schedule widget and the
/// assistant's answers.
abstract final class BookmarkSync {
  static void event(int eventId, bool isBookmarked, {bool fromSiri = false}) {
    AssistantService.noteBookmark('event:$eventId', isBookmarked);
    if (Get.isRegistered<HomeViewController>()) {
      Get.find<HomeViewController>().applyEventBookmark(eventId, isBookmarked);
    }
    if (Get.isRegistered<UpcomingEventsController>()) {
      Get.find<UpcomingEventsController>().applyEventBookmark(
        eventId,
        isBookmarked,
      );
    }
    if (Get.isRegistered<BookmarkViewController>()) {
      Get.find<BookmarkViewController>().applyEventBookmark(
        eventId,
        isBookmarked,
      );
    }
    if (Get.isRegistered<CalendarViewController>()) {
      Get.find<CalendarViewController>().applyEventBookmark(
        eventId,
        isBookmarked,
      );
    }
    if (!fromSiri) {
      SiriBridgeService.current?.reportBookmark('event', eventId, isBookmarked);
    }
    HomeWidgetService.current?.onBookmarkChanged(
      item: (isEvent: true, id: eventId),
      isBookmarked: isBookmarked,
      fromSiri: fromSiri,
    );
  }

  static void job(int jobId, bool isBookmarked, {bool fromSiri = false}) {
    AssistantService.noteBookmark('job:$jobId', isBookmarked);
    if (Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    if (Get.isRegistered<NewNurseJobsController>()) {
      Get.find<NewNurseJobsController>().applyJobBookmark(jobId, isBookmarked);
    }
    if (Get.isRegistered<BookmarkViewController>()) {
      Get.find<BookmarkViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    if (Get.isRegistered<CalendarViewController>()) {
      Get.find<CalendarViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    CompanyDetailController.applyJobBookmarkEverywhere(jobId, isBookmarked);
    if (!fromSiri) {
      SiriBridgeService.current?.reportBookmark('job', jobId, isBookmarked);
    }
    HomeWidgetService.current?.onBookmarkChanged(
      item: (isEvent: false, id: jobId),
      isBookmarked: isBookmarked,
      fromSiri: fromSiri,
    );
  }

  /// Volunteer bookmarks are kept apart from event bookmarks, DU-IT events
  /// posted as volunteering included.
  static void volunteer(int programId, bool isBookmarked) {
    AssistantService.noteBookmark('volunteer:$programId', isBookmarked);
    if (Get.isRegistered<BookmarkViewController>()) {
      Get.find<BookmarkViewController>().applyVolunteerBookmark(
        programId,
        isBookmarked,
      );
    }
    if (Get.isRegistered<VolunteerFeedController>()) {
      Get.find<VolunteerFeedController>().applyVolunteerBookmark(
        programId,
        isBookmarked,
      );
    }
    VolunteerDetailController.applyBookmarkEverywhere(programId, isBookmarked);
    VolunteerOrganizationController.applyBookmarkEverywhere(
      programId,
      isBookmarked,
    );
  }
}
