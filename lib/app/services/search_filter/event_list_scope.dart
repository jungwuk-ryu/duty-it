import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:get/get.dart';

/// A list of events as it is now, but for the filter that all of them share:
/// the tab's or the bookmarks, what it is searched for, and its order.
class EventListScope {
  const EventListScope({
    this.sort = EventSortingType.latest,
    this.searchKeyword,
    this.isBookmarks = false,
  });

  /// The server also leaves out what lacks the date it goes by.
  final EventSortingType sort;
  final String? searchKeyword;
  final bool isBookmarks;

  /// The types [filter] leaves in the list. Volunteering has a list of its own
  /// beside events, but bookmarks keep what was saved before it had.
  EventTypeQuery typesOf(SearchFilter filter) {
    final catalog = EventTypeCatalogService.current;
    return isBookmarks
        ? catalog.queryFor(filter.typeCodes)
        : catalog.feedQueryFor(filter.typeCodes);
  }

  /// Asks for a page of what [filter] leaves: of the events that ended, or of
  /// the others, which come before them.
  Future<RequestResult<EventsResponse>> load(
    SearchFilter filter, {
    bool hasEnded = false,
    String? cursor,
    required int size,
  }) => Get.find<ApiClient>().getEvents(
    finished: hasEnded,
    bookmarked: isBookmarks,
    cursor: cursor,
    size: size,
    field: sort.field,
    searchKeyword: searchKeyword,
    hostId: filter.host?.id,
    types: typesOf(filter),
    withoutClosed: filter.withoutClosed,
    eventDateFrom: filter.eventDateFrom,
    eventDateTo: filter.eventDateTo,
    recruitmentDateFrom: filter.effectiveRecruitmentFrom,
    recruitmentDateTo: filter.effectiveRecruitmentTo,
  );
}
