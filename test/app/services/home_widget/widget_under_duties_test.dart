import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// The file of what stands under the duties. What iOS and Android make of it,
/// their own tests say from the same fixture.
void main() {
  final fixture =
      (jsonDecode(File('test/fixtures/home_widgets.json').readAsStringSync())
              as Map<String, dynamic>)['underDuties']
          as Map<String, dynamic>;
  List<Map<String, dynamic>> list(Object? value) =>
      (value as List).cast<Map<String, dynamic>>();

  CalendarChip chip(
    String label,
    String first, {
    String? last,
    CalendarEntryType type = CalendarEntryType.device,
    int count = 1,
    String at = '00:00',
  }) => CalendarChip(
    type: type,
    label: label,
    firstDay: dutyDate(first),
    lastDay: dutyDate(last ?? first),
    time: dutyTime('$first $at'),
    count: count,
  );

  Map<String, dynamic> read(WidgetUnderDuties made) =>
      jsonDecode(jsonEncode(made)) as Map<String, dynamic>;

  group('entries', () {
    EntriesUnderDuties entries(List<CalendarChip> chips) =>
        EntriesUnderDuties.of(
          chips,
          from: dutyDate(fixture['from'] as String),
          to: dutyDate(fixture['to'] as String),
        );
    late final cases = entries([
      for (final it in list(fixture['entries']))
        chip(
          it['label'] as String,
          it['first'] as String,
          last: it['last'] as String,
          type: CalendarEntryType.values.byName(it['type'] as String),
          count: it['count'] as int? ?? 1,
          at: it['at'] as String,
        ),
    ]);

    test('are what the widgets were tested with', () {
      expect(read(cases), fixture['file']);
      for (final week in list(fixture['weeks'])) {
        final lines = week['lines'] as List;
        final marks = DutyWeekMarks.of(
          cases.chips,
          weekStart: dutyDate(week['week'] as String),
          rows: lines.length,
          firstColumn: week['first'] as int,
          lastColumn: week['last'] as int,
        );
        expect(
          [
            for (final row in marks.rows)
              [
                for (final mark in row)
                  '${mark.fromBefore ? '<' : ''}${mark.chip.label} '
                      '${mark.first}-${mark.last}${mark.goesOn ? '>' : ''}',
              ],
          ],
          lines,
          reason: '$week',
        );
        expect(marks.hidden, week['left'], reason: '$week');
      }
    });

    test('have each name once, and at last the one that may be cut', () {
      expect(EntriesUnderDuties.namesOf('치과'), ['치과']);
      expect(EntriesUnderDuties.namesOf(' 제주 여행 '), [
        '제주 여행',
        '여행',
        '제주',
        '여행',
      ]);
      expect(EntriesUnderDuties.namesOf('3기 신입회원 모집'), [
        '3기 신입회원 모집',
        '3기 신입회원',
        '신입회원',
      ]);
      // The year is on the calendar, and how to apply on the page.
      expect(EntriesUnderDuties.namesOf('[학회] 2027년 통계특강 선발 공지').skip(1), [
        '통계특강',
      ]);
    });

    test('have no name longer than a week', () {
      final names = EntriesUnderDuties.namesOf('가 ${'나' * 60}');
      expect(names, ['나' * 40]);
      expect(
        EntriesUnderDuties.namesOf('중환자 간호 ${'특강 ' * 20}'),
        everyElement(predicate<String>((name) => name.runes.length <= 40)),
      );
      // No letter is cut in two.
      expect(EntriesUnderDuties.namesOf('🎂' * 41).single.runes, hasLength(40));
    });

    test('keep to the days a widget can be turned to', () {
      final made = entries([
        chip('전', '2026-11-28'),
        chip('걸침', '2026-11-20', last: '2026-11-29'),
        chip('끝', '2027-02-06', last: '2027-02-09'),
        chip('뒤', '2027-02-07'),
      ]);
      expect([for (final chip in made.chips) chip.label], ['걸침', '끝']);
    });

    test('leave the farthest out when there are too many', () {
      DateTime dayOf(int index) =>
          DutyRoster.dayAfter(dutyDate('2026-12-01'), index ~/ 10);
      final made = entries([
        for (var i = 0; i < 600; i++)
          chip(
            '$i',
            AppUtils.formatIsoDate(dayOf(i)),
            type: CalendarEntryType.eventDays,
          ),
      ]);
      expect(made.chips, hasLength(500));
      expect(
        made.chips.map((chip) => chip.firstDay).reduce(_later),
        dayOf(499),
      );
    });
  });

  group('a friend', () {
    final friend = fixture['friend'] as Map<String, dynamic>;
    final first = dutyDate(friend['first'] as String);
    final last = dutyDate(friend['last'] as String);
    final days = [
      for (var day = first; !day.isAfter(last); day = DutyRoster.dayAfter(day))
        day,
    ];

    test('is what the widgets were tested with', () {
      final theirs = SharedRoster.of(
        dutyRoster(friend['first'] as String, friend['ids'] as String),
        from: first,
        to: last,
      );
      final made = FriendUnderDuties(
        name: friend['name'] as String,
        types: {for (final day in days) day: ?theirs.typeOn(day)},
        sharedOff: theirs.offWith(
          dutyRoster(friend['first'] as String, friend['mine'] as String),
          days,
        ),
      );
      expect(read(made), friend['file']);
    });
  });

  test('nothing at all is a file as well', () {
    expect(read(const NothingUnderDuties()), {'version': 1});
  });

  test('what was chosen is read as it was written', () {
    for (final choice in const [
      UnderEntries(),
      UnderNothing(),
      UnderFriend(7),
    ]) {
      final kept = jsonDecode(jsonEncode(choice.toValue()));
      expect(UnderDuties.fromValue(kept), choice);
    }
  });

  test('a choice nobody can read shows nothing', () {
    for (final value in [
      '',
      'everything',
      3,
      {'friend': '7'},
      {'ward': 1},
      const <Object?>[],
    ]) {
      expect(UnderDuties.fromValue(value), const UnderNothing());
    }
  });
}

DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
