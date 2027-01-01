import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/services/duty/phone_look.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';

void main() {
  const letters = 'DDEEOONNOODDEEOODDNNOOEEDDOONNO';
  final december = DateTime(2026, 12);
  final roster = dutyRoster('2026-12-01', letters.split('').join(' '));

  PhoneLook at(
    List<Event> events, {
    Set<String> readOnly = const {},
    Set<String> outings = const {},
  }) => PhoneLook.at(
    events,
    roster: roster,
    readOnly: readOnly,
    outings: outings,
  );

  /// The titles of those among [events] that are appointments of one's own.
  List<String> own(
    List<Event> events, {
    Set<String> readOnly = const {},
    Set<String> outings = const {},
  }) {
    final look = at(events, readOnly: readOnly, outings: outings);
    return [
      for (final event in events)
        if (!look.foreign.contains(event.instanceId)) event.title,
    ];
  }

  test('what has hours is an appointment', () {
    final day = DateTime(2026, 12, 9);
    expect(own([phoneEvent('치과', day, hours: '14:00-15:00')]), ['치과']);
  });

  test('what was called off or takes no time is none', () {
    final day = DateTime(2026, 12, 9);
    expect(
      own([
        phoneEvent(
          '회식',
          day,
          hours: '19:00-21:00',
          status: EventStatus.canceled,
        ),
        phoneEvent(
          '생방송',
          day,
          hours: '20:00-22:00',
          availability: EventAvailability.free,
        ),
        phoneEvent(
          '상담',
          day,
          hours: '10:00-11:00',
          status: EventStatus.tentative,
          availability: EventAvailability.tentative,
        ),
      ]),
      ['상담'],
    );
  });

  test('a calendar that can only be read is somebody else’s', () {
    final day = DateTime(2026, 12, 9);
    expect(
      own(
        [
          phoneEvent('야구', day, hours: '18:30-22:00', calendar: 'club'),
          phoneEvent('치과', day, hours: '14:00-15:00'),
        ],
        readOnly: {'club'},
      ),
      ['치과'],
    );
  });

  test('whole days count where one is away', () {
    final first = DateTime(2026, 12, 9);
    final last = DateTime(2026, 12, 11);
    final written = phoneEvent('부산', first, to: last);
    final events = [
      for (final title in [
        '시험 기간',
        '제주 여행',
        '오사카 2박 3일',
        '간호사회 워크숍',
        '봄 학회',
        '동기 MT',
        '커밋 정리',
        '박씨네 이사',
      ])
        phoneEvent(title, first, to: last),
      written,
    ];
    const away = ['제주 여행', '오사카 2박 3일', '간호사회 워크숍', '봄 학회', '동기 MT'];
    expect(own(events), away);
    // One that was written down in Duit is known to be.
    expect(own(events, outings: {written.eventId}), [...away, '부산']);
  });

  test('duties are none, whoever has them', () {
    final mine = phoneEventsOf(december, letters);
    final theirs = [
      for (final (index, letter)
          in 'EEDDDOONNNOODDDOOEEEOONNNOODDDO'.split('').indexed)
        phoneEvent(
          letter,
          DateTime(2026, 12, index + 1),
          hours: switch (letter) {
            'D' => '07:00-15:00',
            'E' => '15:00-23:00',
            'N' => '23:00-07:00',
            _ => null,
          },
          calendar: 'theirs',
        ),
    ];
    final dentist = phoneEvent(
      '치과',
      DateTime(2026, 12, 9),
      hours: '14:00-15:00',
    );
    final look = at([...mine, ...theirs, dentist]);
    expect(own([...mine, ...theirs, dentist]), ['치과']);
    expect(look.duties, hasLength(mine.length + theirs.length));
    // Mine are in the roster already, the other ones stay to be seen.
    expect(look.repeated, {for (final event in mine) event.instanceId});
  });

  test('two looks at the same are equal', () {
    final events = phoneEventsOf(december, letters);
    expect(at(events), at(events));
    expect(at(events).hashCode, at(events).hashCode);
    expect(at(events), isNot(at(events.take(12).toList())));
    expect(at(const []), const PhoneLook());
  });
}
