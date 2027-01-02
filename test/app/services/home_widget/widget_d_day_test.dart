import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/services/home_widget/widget_d_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// What the file for the widget of the D-day says. The widgets are held to the
/// same fixture on their side.
void main() {
  final fixture =
      (jsonDecode(File('test/fixtures/home_widgets.json').readAsStringSync())
              as Map<String, dynamic>)['dDay']
          as Map<String, dynamic>;
  final trip = DDay(
    date: dutyDate(fixture['date'] as String),
    name: fixture['name'] as String,
  );
  final roster = dutyRoster(
    fixture['first'] as String,
    fixture['roster'] as String,
  );

  WidgetDDay read({DDay? dDay, String? now}) => WidgetDDay.of(
    dDay ?? trip,
    now: dutyTime((now ?? fixture['now'] as String).replaceFirst('T', ' ')),
    roster: roster,
  );

  test('has the file the widgets read', () {
    expect(jsonDecode(jsonEncode(read())), fixture['file']);
  });

  test('says at each moment what the widgets do', () {
    final file = read();
    for (final item
        in (fixture['shown'] as List).cast<Map<String, dynamic>>()) {
      final at = item['now'] as String;
      final now = dutyTime(at.replaceFirst('T', ' '));
      final hidesNames = item['hidesNames'] == true;
      expect(file.figure(now) ?? '', item['figure'], reason: at);
      if (file.figure(now) == null) continue;
      expect(file.name(hidesNames: hidesNames), item['name'], reason: at);
      expect(file.line(now), item['line'], reason: at);
      expect(file.momentAt(now)?.marks ?? '', item['marks'], reason: at);
    }
  });

  test('stays the same through the day', () {
    expect(
      jsonEncode(read(now: '2026-12-28T00:00')),
      jsonEncode(read(now: '2026-12-28T23:59')),
    );
  });

  test('is called by its date while it has no name', () {
    final file = read(dDay: DDay(date: trip.date));
    expect(file.name(), '1월 2일');
    expect(file.name(hidesNames: true), '디데이');
  });

  test('is none once it has gone by', () {
    expect(read(now: '2027-01-03T00:00'), same(WidgetDDay.none));
    expect(WidgetDDay.none.toJson(), isNot(contains('date')));
  });

  test('says nothing of duties too far ahead to be known', () {
    final far = read(
      dDay: DDay(date: dutyDate('2027-06-01'), name: '이사'),
    );
    final now = dutyTime('2026-12-28 09:00');
    expect(far.figure(now), 'D-155');
    expect(far.momentAt(now)!.marks, isEmpty);
    expect(far.line(now), startsWith('정해진 근무 '));
    // What was worked out has run out. The days still count.
    final late = dutyTime('2027-03-20 09:00');
    expect(far.figure(late), 'D-73');
    expect(far.line(late), '6월 1일 (화)');
  });
}
