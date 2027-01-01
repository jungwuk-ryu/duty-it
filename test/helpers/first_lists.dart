import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';

/// Answers with lists of its own, as the server does with what closes next.
class FirstLists extends ApiClient {
  FirstLists({this.events = const [], this.jobs = const []});

  List<Event> events;
  final List<JobPosting> jobs;

  /// The days events were asked for.
  final asked = <({DateTime? from, DateTime? to})>[];

  /// What the next answer waits for.
  Future<void>? delay;

  /// The server cannot be reached.
  bool isDown = false;

  @override
  // Nobody signs in here.
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool withoutClosed = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    asked.add((from: eventDateFrom, to: eventDateTo));
    final found = events;
    await delay;
    return isDown
        ? RequestFail(null)
        : RequestSuccess(
            EventsResponse(
              events: found,
              pageInfo: EventsPageInfo(
                hasNext: false,
                nextCursor: null,
                pageSize: size,
              ),
            ),
          );
  }

  @override
  Future<RequestResult<JobPostingsResponse>> getJobPostings({
    String? cursor,
    required bool bookmarked,
    int size = 10,
    String field = 'CREATED_AT',
    required List<WorkRegion> workRegions,
    required List<JobEmploymentType> employmentTypes,
    String? searchKeyword,
    int? companyId,
    NearbyOrigin? origin,
    int? radiusKm,
  }) async => isDown
      ? RequestFail(null)
      : RequestSuccess(
          JobPostingsResponse(
            jobs: jobs,
            pageInfo: CursorPageInfo(
              hasNext: false,
              nextCursor: null,
              pageSize: size,
            ),
          ),
        );
}
