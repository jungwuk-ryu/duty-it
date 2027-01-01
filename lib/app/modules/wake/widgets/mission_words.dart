import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter/material.dart';

/// How the ways to turn an alarm off are called and drawn.
extension WakeMissionWords on WakeMission {
  String get label => switch (this) {
    WakeMission.scan => '물건 찍기',
    WakeMission.duty => '오늘 근무 고르기',
    WakeMission.light => '불 켜기',
    WakeMission.walk => '걷기',
    WakeMission.drip => '방울 수 계산',
    WakeMission.mix => '매번 다르게',
  };

  String get hint => switch (this) {
    WakeMission.scan => '사원증이나 욕실 물건',
    WakeMission.duty => '요일을 헷갈린 날도',
    WakeMission.light => '방이 밝아질 때까지',
    WakeMission.walk => '서른 걸음',
    WakeMission.drip => '한 문제',
    WakeMission.mix => '익숙해지지 않게',
  };

  IconData get icon => switch (this) {
    WakeMission.scan => Icons.center_focus_strong_rounded,
    WakeMission.duty => Icons.event_note_rounded,
    WakeMission.light => Icons.lightbulb_outline_rounded,
    WakeMission.walk => Icons.directions_walk_rounded,
    WakeMission.drip => Icons.water_drop_outlined,
    WakeMission.mix => Icons.shuffle_rounded,
  };

  /// What it says while it rings.
  String promiseWith(WakeThing thing) => switch (this) {
    WakeMission.scan => switch (thing) {
      WakeThing.badge => '사원증을 찍으면 꺼져요',
      WakeThing.bath => '욕실에 둔 물건을 찍으면 꺼져요',
      WakeThing.door => '현관 QR을 찍으면 꺼져요',
    },
    WakeMission.light => '방 불을 켜면 꺼져요',
    WakeMission.walk => '서른 걸음 걸으면 꺼져요',
    WakeMission.drip => '방울 수를 맞히면 꺼져요',
    WakeMission.duty || WakeMission.mix => '오늘 근무를 고르면 꺼져요',
  };
}
