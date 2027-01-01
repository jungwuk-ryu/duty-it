import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_list_groups.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_volunteer_server.dart';

void main() {
  // Noon in Korea, on a Sunday.
  setUp(() => VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3));
  tearDown(() => VolunteerListing.clock = DateTime.now);

  test('by deadline they fall into how soon they close', () {
    String group(VolunteerProgram program) =>
        VolunteerListGroups.of(program, VolunteerSortingType.deadline);
    String closing(DateTime? day) => group(volunteerProgram(1, closes: day));
    expect(closing(DateTime.utc(2026, 12, 27)), '오늘 마감');
    expect(closing(DateTime.utc(2026, 12, 28)), '내일 마감');
    expect(closing(DateTime.utc(2027, 1, 3)), '일주일 안에 마감');
    expect(closing(DateTime.utc(2027, 1, 4)), '그 뒤에 마감');
    expect(closing(null), '마감일을 알 수 없는 봉사');
    expect(closing(DateTime.utc(2026, 12, 26)), '모집이 끝난 봉사');
    expect(
      group(volunteerProgram(1, status: VolunteerStatus.closed)),
      '모집이 끝난 봉사',
    );
  });

  test('one whose deadline is made up stays with those around it', () {
    // The list is in the order of it. That it is to be looked up, the line
    // says itself.
    final end = DateTime.utc(2026, 12, 31);
    final event = volunteerProgram(
      1,
      sources: {VolunteerSource.duit},
      end: end,
      closes: end,
    );
    expect(VolunteerListing.of(event).lastDayToApply, isNull);
    expect(
      VolunteerListGroups.of(event, VolunteerSortingType.deadline),
      '일주일 안에 마감',
    );
  });

  test('the latest fall into the days they came in', () {
    String group(DateTime? at) => VolunteerListGroups.of(
      volunteerProgram(1, lastPostedAt: at),
      VolunteerSortingType.latest,
    );
    expect(group(DateTime(2026, 12, 27, 9)), '오늘 올라온 봉사');
    expect(group(DateTime(2026, 12, 26, 23, 59)), '어제 올라온 봉사');
    expect(group(DateTime(2026, 12, 23)), '12월 23일 수요일');
    expect(group(null), '등록일을 알 수 없는 봉사');
  });
}
