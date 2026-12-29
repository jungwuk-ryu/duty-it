import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts as the account starts it', () {
    const usual = WakeSettings();
    expect(WakeSettings.fromValue(const {}), usual);
    expect(
      WakeSettings.fromValue(const {
        'missionDays': null,
        'mission': null,
        'missionItem': null,
      }),
      usual,
    );
    expect(
      [
        for (final kind in DutyKind.values)
          if (usual.ringsFor(kind)) kind,
      ],
      [DutyKind.day, DutyKind.night, DutyKind.education],
    );
  });

  test('is kept and read again as it was', () {
    const settings = WakeSettings(
      dayOn: false,
      eveningOn: true,
      eveningWakeMinute: 540,
      nightOn: false,
      educationOn: false,
      missionDays: MissionDays.early,
      mission: WakeMission.mix,
      thing: WakeThing.door,
      asksAgain: false,
      vibratesFirst: true,
      wakesTogether: false,
      checksEvening: false,
      ringsOnTablet: true,
    );
    expect(WakeSettings.fromValue(settings.toValue()), settings);
    expect(settings, isNot(const WakeSettings()));
    // The server takes letters and digits only.
    for (final name in [
      for (final each in MissionDays.values) each.code,
      for (final each in WakeMission.values) each.code,
      for (final each in WakeThing.values) each.code,
    ]) {
      expect(name, matches(RegExp(r'^[A-Za-z0-9]{1,32}$')));
    }
  });

  test('takes a word it does not know for the usual', () {
    final settings = WakeSettings.fromValue(const {
      'missionDays': 'SUNDAYS',
      'mission': 'SING',
      'missionItem': 'CAT',
    });
    expect(settings, const WakeSettings());
  });

  test('knows what was turned off this once', () {
    const day = WakeDay(skipsNap: true);
    expect(WakeDay.fromValue(day.toValue()), day);
    expect(WakeDay.fromValue(const {}), WakeDay.none);
  });
}
