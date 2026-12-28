import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathering_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';

void main() {
  late FriendSpace space;
  late CustomCalendarController month;

  Future<void> open(
    WidgetTester tester, {
    Map<String, String> starts = const {},
    void Function(FriendSpace space)? before,
  }) async {
    space = await FriendSpace.open(
      names: const [],
      before: (space) {
        final people = [
          for (final name in ['김서연', '박지우']) space.meet(name),
        ];
        space.server.gather(
          space.me,
          people,
          starts: {
            for (final MapEntry(key: name, value: day) in starts.entries)
              name == '나' ? space.me : space.people[name]!: day,
          },
        );
        before?.call(space);
      },
    );
    space.duty.store.saveSettings(
      const DutySpaceSettings(role: DutyRole.waiting),
    );
    await tester.pump();
    month = CustomCalendarController(DateTime(2026, 12))..init();
    addTearDown(month.dispose);
    await tester.pump();
  }

  List<CalendarEntry> ofFirstDays() => [
    for (final entry in month.entries)
      if (entry.type == CalendarEntryType.firstDay) entry,
  ];

  testWidgets('the first day at work stands in its month', (tester) async {
    await open(tester, starts: {'나': '2026-12-21', '김서연': '2026-12-21'});
    final entry = ofFirstDays().single;
    expect(entry.startDay, dutyDate('2026-12-21'));
    expect(entry.title, '첫 출근');
    expect(entryDetailText(entry), '김서연님도 같은 날이에요');
    expect(month.chips.map((chip) => chip.label), ['첫 출근']);
    expect(month.entriesOn(dutyDate('2026-12-21')), [entry]);
    await closeFriends(tester);
  });

  testWidgets('comes and goes with what I say', (tester) async {
    await open(tester, starts: {'김서연': '2026-12-21'});
    expect(ofFirstDays(), isEmpty);
    final id = space.service.book.value.groups.single.id;
    await space.service.saveStartDate(id, dutyDate('2026-12-28'));
    await tester.pump();
    expect(ofFirstDays().single.startDay, dutyDate('2026-12-28'));
    expect(entryDetailText(ofFirstDays().single), isEmpty);
    await space.service.saveStartDate(id, dutyDate('2027-01-04'));
    await tester.pump();
    expect(ofFirstDays(), isEmpty);
    await closeFriends(tester);
  });

  testWidgets('is there once, whoever I told of it', (tester) async {
    await open(
      tester,
      starts: {'나': '2026-12-21', '김서연': '2026-12-21'},
      before: (space) => space.server.gather(
        space.me,
        [space.people['박지우']!, space.meet('이하은')],
        name: '학교 친구',
        starts: {space.me: '2026-12-21', space.people['이하은']!: '2026-12-21'},
      ),
    );
    expect(entryDetailText(ofFirstDays().single), '같은 날 시작하는 사람이 2명이에요');
    await closeFriends(tester);
  });

  testWidgets('does not pass for the month having loaded', (tester) async {
    await open(tester, starts: {'나': '2026-12-21'});
    space.duty.calendar.data = const CalendarMonthData();
    month.retry();
    await tester.pump();
    expect(ofFirstDays(), hasLength(1));
    expect(month.isLoading, isTrue);
    await closeFriends(tester);
  });

  testWidgets('leads to those who start as well', (tester) async {
    await open(tester, starts: {'나': '2026-12-21'});
    await pumpDutyPage(
      tester,
      Scaffold(body: CalendarEntryCard(ofFirstDays().single)),
    );
    await tester.tap(find.text('첫 출근'));
    await tester.pumpAndSettle();
    expect(find.byType(GatheringSheet), findsOneWidget);
    await closeFriends(tester);
  });
}
