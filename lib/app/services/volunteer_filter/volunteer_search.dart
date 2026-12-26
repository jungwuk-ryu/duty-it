import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:get/get.dart';

/// The programs known to run when the person is free come first, and after
/// them those whose days or hours nobody can tell.
enum VolunteerSearchPart { certain, unsure }

/// Where a stretch of a search starts.
typedef VolunteerSearchStart = ({VolunteerSearchPart part, String? cursor});

/// Programs that follow each other, and where those after them start. Null
/// at the end of the search.
typedef VolunteerStretch = ({
  List<VolunteerProgram> programs,
  VolunteerSearchStart? next,
});

/// The volunteer programs that a filter leaves, for the list and for the
/// count on the filter page alike.
class VolunteerSearch {
  const VolunteerSearch(
    this.filter, {
    this.sort = VolunteerSortingType.deadline,
    this.keyword,
  });

  final VolunteerFilter filter;
  final VolunteerSortingType sort;
  final String? keyword;

  static const VolunteerSearchStart beginning = (
    part: VolunteerSearchPart.certain,
    cursor: null,
  );

  static const int _pageSize = 20;

  /// The most the server gives at once. Most of what comes when it is asked
  /// for the unsure ones is not among them.
  static const int mostAtOnce = 50;

  /// Enough of them to show before asking for more.
  static const int _enough = 10;
  static const int _mostRequests = 6;

  /// Programs from [start] on, at least one unless there are no more. A
  /// stretch ends with the part it is in, so that nobody waits for unsure
  /// ones to see the certain. [isShown] tells what the list already has, and
  /// [patience] after how many requests for nothing to give up.
  Future<RequestResult<VolunteerStretch>> load(
    VolunteerSearchStart start, {
    int size = _pageSize,
    int? patience,
    required bool Function() isCurrent,
    required bool Function(int id) isShown,
  }) async {
    final programs = <VolunteerProgram>[];
    // The server would be asked to its last page to find nothing.
    VolunteerSearchStart? next = VolunteerListing.isOver(filter.freeTime)
        ? null
        : start;
    for (var requests = 0; next != null; requests++) {
      final here = next;
      if (programs.isEmpty) {
        if (requests == patience) return RequestFail(null);
      } else if (programs.length >= _enough ||
          requests >= _mostRequests ||
          here.part != start.part) {
        break;
      }
      final result = await _request(here, size);
      if (result case RequestSuccess(data: final page) when isCurrent()) {
        programs.addAll([
          for (final program in page.programs)
            if (_belongs(program, here.part, isShown)) program,
        ]);
        next = _after(here, page);
        continue;
      }
      // What has come is worth showing, and the rest is asked for again.
      if (programs.isNotEmpty && isCurrent()) break;
      return result is RequestFail ? result : RequestFail(null);
    }
    return RequestSuccess((programs: _surestFirst(programs), next: next));
  }

  /// The server leaves one that is held on a single day out of the certain
  /// where it does not have the day of the week. It goes before the unsure.
  List<VolunteerProgram> _surestFirst(List<VolunteerProgram> programs) => [
    ...programs.where(isSure),
    ...programs.where((program) => !isSure(program)),
  ];

  /// Whether [program] is known to run when the person is free.
  bool isSure(VolunteerProgram program) =>
      VolunteerListing.of(program).fit(filter.freeTime) == VolunteerFit.yes;

  Future<RequestResult<VolunteerProgramPage>> _request(
    VolunteerSearchStart from,
    int size,
  ) {
    final free = filter.freeTime;
    final isCertain = from.part == VolunteerSearchPart.certain;
    return Get.find<ApiClient>().getVolunteers(
      cursor: from.cursor,
      size: isCertain ? size : mostAtOnce,
      sort: sort,
      categories: filter.categories,
      eligibility: filter.eligibility,
      regions: filter.regions,
      dates: free.days,
      // With either of these the server leaves out the programs whose days
      // or hours it does not know.
      weekdays: !isCertain || !free.asksDays
          ? const {}
          : free.days.isEmpty
          ? free.weekdays
          : {for (final day in free.days) Weekday.of(day)},
      timeSlots: isCertain && free.asksTime ? free.timeSlots : const {},
      online: filter.online,
      includeUpcoming: filter.includeUpcoming,
      keyword: keyword,
    );
  }

  bool _belongs(
    VolunteerProgram program,
    VolunteerSearchPart part,
    bool Function(int id) isShown,
  ) {
    final listing = VolunteerListing.of(program);
    // The server does not know what only the title tells.
    if (listing.isClosed) return false;
    if (filter.online == false && listing.isRemote) return false;
    if (!filter.freeTime.asksAnything) return true;
    final fit = listing.fit(filter.freeTime);
    return switch (part) {
      VolunteerSearchPart.certain => fit == VolunteerFit.yes,
      VolunteerSearchPart.unsure =>
        fit != VolunteerFit.no && !isShown(program.id),
    };
  }

  VolunteerSearchStart? _after(
    VolunteerSearchStart from,
    VolunteerProgramPage page,
  ) {
    final cursor = page.pageInfo.nextCursor;
    // A cursor that does not move would ask for the same page forever.
    if (page.pageInfo.hasNext && cursor != null && cursor != from.cursor) {
      return (part: from.part, cursor: cursor);
    }
    return from.part == VolunteerSearchPart.certain &&
            filter.freeTime.asksAnything
        ? (part: VolunteerSearchPart.unsure, cursor: null)
        : null;
  }
}
