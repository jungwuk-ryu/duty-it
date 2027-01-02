import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// The file the roster widgets on iOS and Android read. Their own tests take
/// it from the same fixture, and say what they make of it.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/home_widgets.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final duty = fixture['duty'] as Map<String, dynamic>;
  List<Map<String, dynamic>> list(Object? value) =>
      (value as List).cast<Map<String, dynamic>>();

  int minute(String clock) {
    final parts = clock.split(':').map(int.parse).toList();
    return parts.first * 60 + parts.last;
  }

  final types = [
    for (final type in list(duty['types']))
      DutyType(
        id: type['id'] as String,
        letter: type['letter'] as String,
        name: type['name'] as String,
        kind: DutyKind.values.byName(type['kind'] as String),
        startMinute: minute(type['start'] as String),
        endMinute: minute(type['end'] as String),
      ),
  ];
  final today = dutyDate(duty['today'] as String);

  Map<String, dynamic> file(
    DutyRoster roster, {
    DateTime? at,
    DutyTiming timing = const DutyTiming(),
  }) => jsonDecode(
    jsonEncode(WidgetDuty.of(roster, today: at ?? today, timing: timing)),
  ) as Map<String, dynamic>;

  test('tells the colors somebody gave a duty', () {
    final roster = dutyRoster(
      duty['first'] as String,
      'D N O',
      types: [
        DutyType.builtInById['D']!.wearing('pink'),
        DutyType.builtInById['N']!,
      ],
    );
    final days = list(file(roster)['days'])
        .where((day) => day['letter'] != null)
        .toList();
    expect(days.first['tone'], [
      0xFFD6E7,
      0x4C1C35,
      0xFFADCF,
      0x612343,
      0x6E1242,
      0xFFADD1,
    ]);
    expect(days[1].containsKey('tone'), isFalse);
    expect(days[2].containsKey('tone'), isFalse);
  });

  test('is what the widgets were tested with', () {
    final roster = dutyRoster(
      duty['first'] as String,
      duty['ids'] as String,
      types: types,
    );
    final timing = DutyTiming(commuteMinutes: duty['commuteMinutes'] as int);
    expect(file(roster, timing: timing), duty['file']);
    // It stays the same all day, so that it is written once.
    expect(
      file(roster, timing: timing, at: dutyTime('2026-12-28 23:59')),
      duty['file'],
    );
  });

  test('says what the app says at every moment in between', () {
    final roster = dutyRoster(
      duty['first'] as String,
      duty['ids'] as String,
      types: types,
    );
    const timing = DutyTiming(commuteMinutes: 40);
    final moments = list(file(roster, timing: timing)['moments']);
    for (var minutes = 0; minutes < 12 * 24 * 60; minutes += 7) {
      final now = today.add(Duration(minutes: minutes));
      final card = WidgetDuty.cardAt(now, roster, timing: timing);
      final moment = moments.lastWhere(
        (value) => !DateTime.parse('${value['from']}Z').isAfter(now),
      );
      expect(
        (moment['title'], moment['detail'], moment['to']),
        (card.title, card.detail, card.to?.toIso8601String().substring(0, 16)),
        reason: '$now',
      );
    }
  });

  test('says in the notification shade what an Android phone does', () {
    final roster = dutyRoster(
      duty['first'] as String,
      duty['ids'] as String,
      types: types,
    );
    const timing = DutyTiming(commuteMinutes: 40);
    for (final value in list(duty['notices'])) {
      final now = value['now'] as String;
      final notice = WidgetDuty.noticeAt(
        DateTime.parse('${now}Z'),
        roster,
        timing: timing,
      );
      expect({
        'now': now,
        'title': notice.title,
        'text': notice.text,
        'label': notice.label,
        'to': notice.to?.toIso8601String().substring(0, 16),
        'letter': notice.type?.letter,
      }, value);
    }
    // Without a way to work, there is no time to leave.
    expect(
      WidgetDuty.noticeAt(dutyTime('2026-12-28 09:00'), roster).text,
      '12.28 월',
    );
  });

  test('tells nobody at home why someone is away', () {
    const own = DutyType(
      id: 'own00001',
      letter: '생',
      name: '생리휴가',
      kind: DutyKind.leave,
    );
    final text = jsonEncode(
      file(
        dutyRoster('2026-12-28', 'sk own00001 V hf sl O', types: const [own]),
      ),
    );
    for (final word in ['병', '생리']) {
      expect(text, isNot(contains(word)));
    }
    for (final word in ['휴가', '연차', '반차', '수면휴가', '오프']) {
      expect(text, contains(word));
    }
  });

  test('asks for the app once it reaches no further', () {
    final roster = dutyRoster(
      '2026-12-01',
      List.filled(52, 'D D E N N O O').join(' '),
    );
    final written = file(roster);
    final last = list(written['moments']).last;
    expect(last['from'], '2027-02-28T00:00');
    expect(last['title'], '듀잇을 한 번 열어 주세요');
    expect(last['isEmpty'], isNull);
    // Half a year of duties, and the empty month after them.
    final days = list(written['days']);
    expect(days.lastWhere((day) => day['letter'] != null)['day'], '2027-05-31');
    expect(jsonEncode(written).length, lessThan(64 * 1024));
  });

  test('counts no nights to somebody who has none', () {
    final months = file(
      dutyRoster('2026-12-01', '${'D E O ' * 10}V'),
    )['months'];
    expect(months, [
      {'month': '2026-12', 'note': '쉬는 날 11'},
    ]);
  });

  test('without a roster leads to putting one in', () {
    final moments = list(file(DutyRoster.empty)['moments']);
    expect(moments, [
      {
        'from': '2026-12-28T00:00',
        'title': '근무표를 넣어 주세요',
        'detail': '다음 근무',
        'isEmpty': true,
      },
    ]);
  });

  test('stands under the app\'s own sky', () {
    String hex(Color color) =>
        color.toARGB32().toRadixString(16).substring(2).toUpperCase();
    for (final value in list(fixture['sky'])) {
      final sky = DutySky.atMinute(minute(value['sample'] as String));
      expect(sky.colors.map(hex), value['colors'], reason: '$value');
      expect(sky.isLight, value['isLight'], reason: '$value');
    }
  });

  /// `0xFFFFE49E` in Dart, `0xFFE49E` in Swift, `#FFE49E` on Android.
  Iterable<String> colors(DutyColors palette) =>
      [
        for (final tone in [
          palette.day,
          palette.evening,
          palette.night,
          palette.off,
          palette.leave,
          palette.education,
        ]) ...[tone.top, tone.bottom, tone.ink],
        palette.sunday,
        palette.saturday,
        palette.outline,
      ].map(
        (color) =>
            color.toARGB32().toRadixString(16).substring(2).toUpperCase(),
      );

  test('iOS wears the app\'s colours', () {
    final style = File('ios/DuitWidgets/DuitDutyStyle.swift')
        .readAsStringSync();
    for (final palette in [DutyColors.light, DutyColors.dark]) {
      for (final color in colors(palette)) {
        expect(style, contains('0x$color'), reason: color);
      }
    }
  });

  test('Android wears the app\'s colours', () {
    Map<String, String> read(String folder) => {
      for (final color
          in RegExp(r'<color name="(\w+)">#(\w{6})</color>').allMatches(
            File('android/app/src/main/res/$folder/colors.xml')
                .readAsStringSync(),
          ))
        color[1]!: color[2]!,
    };
    final names = [
      for (final kind in [
        'day',
        'evening',
        'night',
        'off',
        'leave',
        'education',
      ])
        for (final part in ['top', 'bottom', 'ink']) 'duty_${kind}_$part',
      'duty_sunday',
      'duty_saturday',
      'duty_outline',
    ];
    final light = read('values');
    // What is not there is the same by night.
    final dark = {...light, ...read('values-night')};
    for (final (palette, values) in [
      (DutyColors.light, light),
      (DutyColors.dark, dark),
    ]) {
      expect(names.map((name) => values[name]), colors(palette));
    }
  });
}
