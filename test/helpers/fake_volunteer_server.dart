import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';

/// A program that runs all winter, on days and at hours nobody can tell
/// unless they are given.
VolunteerProgram volunteerProgram(
  int id, {
  String? title,
  String organization = '해솔병원',
  String? summary,
  VolunteerCategory category = VolunteerCategory.medicalSite,
  VolunteerStatus status = VolunteerStatus.open,
  WorkRegion? region = WorkRegion.seoul,
  String? sigungu = '종로구',
  String? place,
  DateTime? opens,
  DateTime? closes,
  DateTime? start,
  DateTime? end,
  bool hasPeriod = true,
  Set<Weekday> weekdays = const {},
  Set<VolunteerTimeSlot> timeSlots = const {},
  int? recruitCount,
  int? appliedCount,
  int openSessionCount = 1,
  Set<VolunteerTag> tags = const {},
  Set<VolunteerEligibility> eligibleFor = const {
    ...VolunteerEligibility.values,
  },
  Set<VolunteerSource> sources = const {VolunteerSource.v1365},
  DateTime? lastPostedAt,
  bool isBookmarked = false,
}) => VolunteerProgram(
  id: id,
  title: title ?? '봉사자 모집 $id',
  organization: VolunteerOrganizationRef(id: 1, name: organization),
  category: category,
  status: status,
  region: region,
  sigungu: sigungu,
  place: place,
  recruitStartDate: opens,
  recruitEndDate: closes,
  activityStartDate: start ?? (hasPeriod ? DateTime.utc(2026, 12) : null),
  activityEndDate: end ?? (hasPeriod ? DateTime.utc(2027, 3, 31) : null),
  weekdays: weekdays.toList(),
  timeSlots: timeSlots.toList(),
  recruitCount: recruitCount,
  appliedCount: appliedCount,
  openSessionCount: openSessionCount,
  tags: tags.toList(),
  eligibleFor: eligibleFor.toList(),
  sources: sources.toList(),
  summary: summary,
  lastPostedAt: lastPostedAt,
  isBookmarked: isBookmarked,
);

typedef VolunteerCall = ({
  String? cursor,
  int size,
  Set<DateTime> dates,
  Set<Weekday> weekdays,
  Set<VolunteerTimeSlot> timeSlots,
  Set<WorkRegion> regions,
  String? keyword,
});

/// Gives the [programs] that the server would. It knows of days and hours
/// only what a card says, and leaves the others out once it is asked for days
/// of the week or for hours.
class FakeVolunteerServer extends ApiClient {
  FakeVolunteerServer([this.programs = const []])
    : super(currentFirebaseUser: () => null);

  List<VolunteerProgram> programs;

  /// Fewer at a time than asked for, for a test of its pages.
  int? pageSize;

  /// Whether it answers the call that comes next.
  bool Function() isUp = () => true;

  /// Holds back every answer until it completes.
  Completer<void>? held;
  final calls = <VolunteerCall>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<VolunteerProgramPage>> getVolunteers({
    String? cursor,
    int size = 20,
    VolunteerSortingType sort = VolunteerSortingType.deadline,
    Iterable<VolunteerCategory> categories = const [],
    VolunteerEligibility eligibility = VolunteerEligibility.all,
    Iterable<WorkRegion> regions = const [],
    Iterable<DateTime> dates = const [],
    Iterable<Weekday> weekdays = const [],
    Iterable<VolunteerTimeSlot> timeSlots = const [],
    bool? online,
    bool includeUpcoming = true,
    String? keyword,
    int? organizationId,
  }) async {
    final isUp = this.isUp();
    final search = ApiClient.volunteerSearchKeyword(keyword);
    calls.add((
      cursor: cursor,
      size: size,
      dates: dates.toSet(),
      weekdays: weekdays.toSet(),
      timeSlots: timeSlots.toSet(),
      regions: regions.toSet(),
      keyword: search,
    ));
    await held?.future;
    if (!isUp) return RequestFail(null);

    final shown = categories.isEmpty
        ? VolunteerCategory.defaultFeed
        : categories.toSet();
    final found = [
      for (final program in programs)
        if (shown.contains(program.category) &&
            program.eligibleFor.contains(eligibility) &&
            (regions.isEmpty || regions.contains(program.region)) &&
            (dates.isEmpty || dates.any((day) => _mayRunOn(program, day))) &&
            (weekdays.isEmpty || weekdays.any(program.weekdays.contains)) &&
            (timeSlots.isEmpty || timeSlots.any(program.timeSlots.contains)) &&
            (online == null || program.isOnline == online) &&
            (includeUpcoming || program.status == VolunteerStatus.open) &&
            (search == null ||
                program.title.contains(search) ||
                program.organization.name.contains(search)))
          program,
    ];
    final from = int.parse(cursor ?? '0');
    final to = (from + (pageSize ?? size)).clamp(0, found.length);
    final hasNext = to < found.length;
    return RequestSuccess(
      VolunteerProgramPage(
        programs: found.sublist(from, to),
        pageInfo: CursorPageInfo(
          hasNext: hasNext,
          nextCursor: hasNext ? '$to' : null,
          pageSize: size,
        ),
      ),
    );
  }

  static bool _mayRunOn(VolunteerProgram program, DateTime day) {
    final VolunteerProgram(
      activityStartDate: start,
      activityEndDate: end,
      :weekdays,
    ) = program;
    return start != null &&
        end != null &&
        !day.isBefore(start) &&
        !day.isAfter(end) &&
        (weekdays.isEmpty || weekdays.contains(Weekday.of(day)));
  }
}
