import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nothing in it as it starts out.
const _other = WakeSettings(
  dayOn: false,
  eveningOn: true,
  eveningWakeMinute: 540,
  nightOn: false,
  napOn: false,
  afterNightOn: false,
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
    expect(WakeSettings.fromValue(_other.toValue()), _other);
    expect(_other, isNot(const WakeSettings()));
    // The server takes letters and digits only.
    for (final name in [
      for (final each in MissionDays.values) each.code,
      for (final each in WakeMission.values) each.code,
      for (final each in WakeThing.values) each.code,
    ]) {
      expect(name, matches(RegExp(r'^[A-Za-z0-9]{1,32}$')));
    }
  });

  test('changes one thing and leaves the rest', () {
    expect(_other.copyWith(), _other);
    final others = _other.toValue();
    final changed = const WakeSettings().copyWith(
      dayOn: _other.dayOn,
      eveningOn: _other.eveningOn,
      eveningWakeMinute: _other.eveningWakeMinute,
      nightOn: _other.nightOn,
      napOn: _other.napOn,
      afterNightOn: _other.afterNightOn,
      educationOn: _other.educationOn,
      missionDays: _other.missionDays,
      mission: _other.mission,
      thing: _other.thing,
      asksAgain: _other.asksAgain,
      vibratesFirst: _other.vibratesFirst,
      wakesTogether: _other.wakesTogether,
      checksEvening: _other.checksEvening,
      ringsOnTablet: _other.ringsOnTablet,
    );
    expect(changed.toValue(), others);
    for (final kind in DutyKind.values.where((kind) => kind.isShift)) {
      final flipped = _other.ringing(kind, isOn: !_other.ringsFor(kind));
      expect(flipped.ringsFor(kind), !_other.ringsFor(kind));
      // Nothing else went with it.
      expect(flipped.ringing(kind, isOn: _other.ringsFor(kind)), _other);
    }
  });

  test('has the two alarms of a night apart', () {
    var settings = const WakeSettings().ringingAtNight(fromNap: false);
    expect((settings.ringsFromNap, settings.ringsAfterNight), (false, true));
    expect(settings.ringsFor(DutyKind.night), isTrue);
    settings = settings.ringingAtNight(afterNight: false);
    expect(settings.ringsFor(DutyKind.night), isFalse);
    // Where the whole night was turned off before they came apart, one of them
    // comes back alone.
    settings = WakeSettings.fromValue(const {'nightOn': false});
    expect((settings.ringsFromNap, settings.ringsAfterNight), (false, false));
    settings = settings.ringingAtNight(afterNight: true);
    expect((settings.ringsFromNap, settings.ringsAfterNight), (false, true));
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
