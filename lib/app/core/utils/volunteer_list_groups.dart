import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/listing_groups.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';

/// The stretches the volunteer list falls into in either order.
abstract final class VolunteerListGroups {
  static String of(VolunteerProgram program, VolunteerSortingType sort) =>
      switch (sort) {
        VolunteerSortingType.latest => _postedOn(program.lastPostedAt),
        VolunteerSortingType.deadline => _closes(program),
      };

  static String _postedOn(DateTime? at) {
    if (at == null) return '등록일을 알 수 없는 봉사';
    final day = at.seoulWallTime;
    return ListingGroups.cameIn(
      DateTime.utc(day.year, day.month, day.day),
      today: VolunteerListing.today,
      what: '올라온 봉사',
    );
  }

  /// By the last day to apply that the list is in the order of, even where it
  /// is made up for an event: such a line says so, and stays with those around
  /// it. A list left open past midnight still holds yesterday's last ones.
  static String _closes(VolunteerProgram program) {
    if (VolunteerListing.of(program).isClosed) return '모집이 끝난 봉사';
    final end = program.recruitEndDate;
    return end == null
        ? '마감일을 알 수 없는 봉사'
        : ListingGroups.closes(end.difference(VolunteerListing.today).inDays);
  }
}
