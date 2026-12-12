import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/company/controllers/company_detail_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:get/get.dart';

/// Each list keeps its own copy of a posting, and the bookmark API toggles.
/// A confirmed result must reach every copy, or a stale icon toggles the
/// server the opposite way from what the user sees.
abstract final class BookmarkSync {
  static void event(int eventId, bool isBookmarked) {
    if (Get.isRegistered<HomeViewController>()) {
      Get.find<HomeViewController>().applyEventBookmark(eventId, isBookmarked);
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
  }

  static void job(int jobId, bool isBookmarked) {
    if (Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    if (Get.isRegistered<BookmarkViewController>()) {
      Get.find<BookmarkViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    if (Get.isRegistered<CalendarViewController>()) {
      Get.find<CalendarViewController>().applyJobBookmark(jobId, isBookmarked);
    }
    CompanyDetailController.applyJobBookmarkEverywhere(jobId, isBookmarked);
  }
}
