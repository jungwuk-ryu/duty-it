import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:duty_it/app/widgets/volunteer_week_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_volunteer_server.dart';
import '../../helpers/shown_text.dart';

void main() {
  // Noon in Korea, on a Sunday.
  setUp(() => VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3));
  tearDown(() => VolunteerListing.clock = DateTime.now);

  Future<void> show(
    WidgetTester tester,
    VolunteerProgram program, {
    VolunteerFreeTime freeTime = const VolunteerFreeTime(),
    bool leadsWithTitle = false,
    bool showsOrganization = true,
    double textScale = 1,
    double width = 390,
    VoidCallback? onTap,
    VoidCallback? onBookmarkTap,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              child: VolunteerProgramTile(
                program: program,
                freeTime: freeTime,
                leadsWithTitle: leadsWithTitle,
                showsOrganization: showsOrganization,
                onTap: onTap ?? () {},
                onBookmarkTap: onBookmarkTap ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  final guiding = volunteerProgram(
    1,
    title: '해솔병원 주말 안내 봉사자 모집',
    summary: '외래에서 환자 안내를 돕는 봉사예요.',
    weekdays: {Weekday.saturday, Weekday.sunday},
    timeSlots: {VolunteerTimeSlot.morning},
    closes: DateTime.utc(2026, 12, 28),
    tags: {VolunteerTag.studentWelcome},
  );

  /// What the week says in words.
  String week(WidgetTester tester) => tester
      .widget<RichText>(
        find
            .descendant(
              of: find.byType(VolunteerWeekCell),
              matching: find.byType(RichText),
            )
            .last,
      )
      .text
      .toPlainText()
      .replaceAll('\u2060', '');

  testWidgets('a program is told by when it runs and what one does', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, guiding);

    expect(week(tester), '주말 오전');
    expect(findText('외래에서 환자 안내를 도와요'), findsOneWidget);
    expect(findText('해솔병원'), findsOneWidget);
    expect(findText('서울 종로구 · 학생 환영 · 내일 마감'), findsOneWidget);
    // It is read out as one, what one does there first.
    expect(
      find.semantics.byLabel(
        '외래에서 환자 안내를 도와요, 해솔병원, 주말 오전, 서울 종로구, 학생 환영, 내일 마감',
      ),
      findsOne,
    );
    semantics.dispose();
  });

  testWidgets('the line and its bookmark are each a tap away', (tester) async {
    final taps = <String>[];
    await show(
      tester,
      guiding,
      onTap: () => taps.add('line'),
      onBookmarkTap: () => taps.add('bookmark'),
    );
    await tester.tap(findText('해솔병원'));
    await tester.tap(find.byTooltip('북마크 저장'));
    expect(taps, ['line', 'bookmark']);
  });

  testWidgets('found by a search, it leads with its title', (tester) async {
    await show(tester, guiding, leadsWithTitle: true);
    expect(findText('주말 안내 봉사자 모집'), findsOneWidget);
    expect(findText('외래에서 환자 안내를 도와요'), findsNothing);
  });

  testWidgets('an organization that lists its own leaves its name out', (
    tester,
  ) async {
    await show(tester, guiding, showsOrganization: false);
    expect(findText('해솔병원'), findsNothing);
    expect(findText('외래에서 환자 안내를 도와요'), findsOneWidget);
  });

  testWidgets('one of a single day has its date', (tester) async {
    final day = DateTime.utc(2027, 1, 2);
    await show(tester, volunteerProgram(1, start: day, end: day));
    expect(find.text('1월 2일'), findsOneWidget);
    expect(week(tester), '토요일');
  });

  testWidgets('what nobody can tell of its days and hours is said', (
    tester,
  ) async {
    const evenings = VolunteerFreeTime(timeSlots: {VolunteerTimeSlot.evening});
    final unknown = volunteerProgram(1);
    await show(tester, unknown);
    expect(week(tester), '요일 확인');
    await show(tester, unknown, freeTime: evenings);
    expect(week(tester), '요일·시간 확인');
    await show(
      tester,
      volunteerProgram(1, timeSlots: {VolunteerTimeSlot.evening}),
      freeTime: evenings,
    );
    expect(week(tester), '저녁\n요일 확인');

    final daily = volunteerProgram(1, weekdays: {...Weekday.values});
    await show(tester, daily);
    expect(week(tester), '매일');
    await show(tester, daily, freeTime: evenings);
    expect(week(tester), '매일\n시간 확인');
    await show(
      tester,
      volunteerProgram(
        1,
        weekdays: {...Weekday.values},
        timeSlots: {...VolunteerTimeSlot.values},
      ),
      freeTime: evenings,
    );
    expect(week(tester), '매일', reason: 'in every part of the day');
  });

  testWidgets('a closed one asks for nothing to be checked', (tester) async {
    await show(
      tester,
      volunteerProgram(
        1,
        status: VolunteerStatus.closed,
        weekdays: {Weekday.monday},
      ),
      freeTime: const VolunteerFreeTime(timeSlots: {VolunteerTimeSlot.evening}),
    );
    expect(week(tester), '월');
    expect(findText('서울 종로구 · 모집 마감'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    await show(tester, volunteerProgram(2, status: VolunteerStatus.closed));
    expect(week(tester), isEmpty);
    expect(find.semantics.byLabel('봉사자 모집 2, 해솔병원, 서울 종로구, 모집 마감'), findsOne);
    semantics.dispose();
  });

  for (final textScale in [1.0, 1.6, 3.0]) {
    testWidgets('a small phone has room for all of it (text $textScale)', (
      tester,
    ) async {
      await show(
        tester,
        volunteerProgram(
          1,
          organization: '한국자원봉사문화진흥원 서울특별시지부 해솔센터',
          summary: '병원 로비에서 처음 온 환자에게 접수와 이동 경로를 알려 드리고 휠체어를 밀어 드리는 봉사예요',
          weekdays: {Weekday.monday, Weekday.wednesday, Weekday.friday},
          timeSlots: {VolunteerTimeSlot.morning, VolunteerTimeSlot.evening},
          sources: {VolunteerSource.v1365, VolunteerSource.vms},
          tags: {VolunteerTag.nursePreferred, VolunteerTag.studentWelcome},
          closes: DateTime.utc(2026, 12, 30),
          end: DateTime.utc(2027, 1, 15),
          openSessionCount: 12,
        ),
        freeTime: const VolunteerFreeTime(weekdays: {Weekday.monday}),
        textScale: textScale,
        width: 320,
      );
      expect(tester.takeException(), isNull);
      expect(week(tester), '월·수·금 오전·저녁');
    });
  }
}
