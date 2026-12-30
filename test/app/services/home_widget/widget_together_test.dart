import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/services/home_widget/widget_together.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// The file the widget of days off together reads. What iOS and Android make
/// of it, their own tests say from the same fixture.
void main() {
  final fixture =
      (jsonDecode(File('test/fixtures/home_widgets.json').readAsStringSync())
              as Map<String, dynamic>)['together']
          as Map<String, dynamic>;
  List<Map<String, dynamic>> list(Object? value) =>
      (value as List).cast<Map<String, dynamic>>();

  /// The widget's file of rosters that all begin on [first].
  WidgetTogether together(
    String mine,
    Map<String, String> friends, {
    String first = '2026-12-08',
    String now = '2026-12-08 12:00',
  }) => WidgetTogether.of(
    now: dutyTime(now),
    roster: dutyRoster(first, mine),
    friends: [
      for (final (index, name) in friends.keys.indexed)
        Friend(id: index, name: name, visibleFrom: dutyDate(first)),
    ],
    rosters: {
      for (final (index, ids) in friends.values.indexed)
        index: SharedRoster.of(
          dutyRoster(first, ids),
          from: dutyDate(first),
          to: dutyDate('2027-02-28'),
        ),
    },
  );

  List<String> daysOf(WidgetTogether together) => [
    for (final day in together.days)
      '${day.day.day}:${day.names.join('·')}~${day.until.hour}',
  ];

  test('is what the widgets were tested with', () {
    final now = (fixture['now'] as String).replaceFirst('T', ' ');
    final file = together(
      fixture['mine'] as String,
      {
        for (final friend in list(fixture['friends']))
          friend['name'] as String: friend['ids'] as String,
      },
      first: fixture['first'] as String,
      now: now,
    );
    expect(jsonDecode(jsonEncode(file)), fixture['file']);
    for (final shown in list(fixture['shown'])) {
      final at = DateTime.parse('${shown['now']}Z');
      final hidesNames = shown['hidesNames'] == true;
      final day = file.next(at);
      expect(
        {
          'title': day?.heading(at) ?? file.title,
          'text': day?.text(hidesNames: hidesNames) ?? file.text,
          'number': '${day?.day.day ?? ''}',
          'short': day?.short(hidesNames: hidesNames) ?? '',
        },
        {
          for (final key in ['title', 'text', 'number', 'short'])
            key: shown[key],
        },
        reason: '$shown',
      );
    }
  });

  test('takes only days off from the morning on', () {
    // The 9th is slept away after the night, the 10th is nobody's but mine.
    final file = together('N O O O D', {'김서연': 'O O D O D'});
    expect(daysOf(file), ['11:김서연~15']);
  });

  test('says nothing of days nobody knows of', () {
    expect(together('- O - O', {'김서연': 'O - O O'}).days, hasLength(1));
    expect(together('O O', {'김서연': '- -'}).days, isEmpty);
  });

  test('starts today, and not before', () {
    final file = together('O O O', {'김서연': 'O O O'}, now: '2026-12-09 18:00');
    // What is left of today is for the widget to say.
    expect(daysOf(file), ['9:김서연~17', '10:김서연~17']);
    expect(file.next(dutyTime('2026-12-09 18:00'))!.day.day, 10);
    expect(file.next(dutyTime('2026-12-09 16:59'))!.day.day, 9);
  });

  test('stays the same all through a day', () {
    String at(String now) => jsonEncode(
      together('O O E O O D O', {'김서연': 'O E O O O O O'}, now: now),
    );
    expect(at('2026-12-08 23:59'), at('2026-12-08 00:00'));
  });

  test('counts until the last of them is busy', () {
    // One starts early on the 9th.
    final file = together('O O', {'김서연': 'O D', '박지우': 'O O'});
    expect(daysOf(file), ['8:김서연·박지우~17', '9:박지우~17']);
  });

  test('says what is missing', () {
    expect(together('O O O', {}).title, '친구를 추가해 주세요');
    expect(together('', {'김서연': 'O'}).title, '근무표를 넣어 주세요');
    // Mine ends today.
    expect(together('O', {'김서연': 'D'}).title, '근무표를 넣어 주세요');
    expect(together('D D', {'김서연': 'O O'}).title, '아직 같이 쉬는 날이 없어요');
    expect(WidgetTogether.nobody.toJson().containsKey('colors'), isFalse);
    expect(together('D D', {'김서연': 'O O'}).toJson()['colors'], hasLength(4));
  });

  test('names two, or one and how many more', () {
    WidgetTogetherDay off(List<String> names) => WidgetTogetherDay(
      day: dutyDate('2026-12-13'),
      until: dutyTime('2026-12-13 17:00'),
      names: names,
    );
    expect(off(['김서연']).text(), '김서연님과 같이\u00A0쉬어요');
    expect(off(['김서연', '박지우']).text(), '김서연 · 박지우님과 같이\u00A0쉬어요');
    expect(off(['김서연', '박지우', '최유나']).text(), '김서연님 외 2명과 같이\u00A0쉬어요');
    expect(off(['김서연', '박지우', '최유나']).short(), '서연 +2');
    expect(off(['Mina']).short(), 'M');
    for (final names in [
      ['김서연'],
      ['김서연', '박지우', '최유나'],
    ]) {
      final day = off(names);
      expect(day.text(hidesNames: true), isNot(contains('서연')));
      expect(day.short(hidesNames: true), isNot(contains('서연')));
    }
  });

  test('keeps the two balls apart', () {
    final names = [
      for (final first in '김이박최정강조윤장임'.split(''))
        for (final given in ['서연', '지우', '하은', '유나']) '$first$given',
    ];
    final reds = <Color>{};
    for (final name in names) {
      final (:mine, :theirs) = WidgetTogether.colorsWith(name);
      expect(theirs, FriendFace.toneOf(name));
      final hue = HSLColor.fromColor(theirs.$1).hue;
      final isReddish = hue < 15 || hue > 345;
      if (isReddish) reds.add(theirs.$1);
      expect(
        mine.$1,
        isReddish ? const Color(0xFFFFC24B) : const Color(0xFFEE7468),
        reason: '$name $hue',
      );
    }
    expect(reds, isNotEmpty);
  });
}
