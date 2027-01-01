import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:get/get.dart';

/// Something in a list that closes soon.
typedef Glimpse = ({String name, int daysLeft});

/// What closes next in the lists, for somebody who has not seen them yet.
/// Empty where the server cannot be reached.
abstract final class FirstLook {
  static const _most = 2;

  /// Of what kind they are: their titles are too long for a glimpse.
  static Future<List<Glimpse>> events({DateTime? now}) async {
    if (!Get.isRegistered<ApiClient>()) return const [];
    final result = await Get.find<ApiClient>().getEvents(
      field: EventSortingType.closingSoon.field,
      size: 20,
      withoutClosed: true,
    );
    if (result is! RequestSuccess<EventsResponse>) return const [];
    return eventsOf(result.data.events, now: now);
  }

  static List<Glimpse> eventsOf(List<Event> events, {DateTime? now}) => _next([
    for (final event in events)
      if (event.recruitmentEndAt case final end?)
        (
          name: compactEventTypeName(event.typeName),
          daysLeft: kstDaysUntil(end, now: now),
        ),
  ]);

  /// Who is hiring new nurses.
  static Future<List<Glimpse>> jobs() async {
    if (!Get.isRegistered<ApiClient>()) return const [];
    final result = await Get.find<ApiClient>().getJobPostings(
      bookmarked: false,
      size: 30,
      field: JobSortingType.closingSoon.field,
      workRegions: const [],
      employmentTypes: const [],
      searchKeyword: '신규',
    );
    if (result is! RequestSuccess<JobPostingsResponse>) return const [];
    return jobsOf(result.data.jobs);
  }

  static List<Glimpse> jobsOf(List<JobPosting> jobs) => _next([
    for (final job in jobs)
      if (NewNurseJobsController.isRecruiting(job))
        if (JobListing.of(job) case final listing
            when listing.deadline.$2 != ListingTone.unsure)
          if (job.daysLeft case final daysLeft?)
            (name: listing.employer, daysLeft: daysLeft),
  ]);

  /// The first of each name. What closes today is too late for somebody who
  /// has just arrived.
  static List<Glimpse> _next(List<Glimpse> found) {
    final names = <String>{};
    return [
      for (final glimpse in found..sort((a, b) => a.daysLeft - b.daysLeft))
        if (glimpse.daysLeft > 0 && names.add(glimpse.name)) glimpse,
    ].take(_most).toList();
  }
}
