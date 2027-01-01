import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/drip_mission.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/duty_mission.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/light_mission.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/scan_mission.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/walk_mission.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/widgets.dart';

/// What somebody does to turn an alarm off. It tells [session] how far they
/// are, and when it is done.
class WakeMissionCard extends StatelessWidget {
  const WakeMissionCard({
    super.key,
    required this.session,
    required this.phone,
    required this.aside,
  });

  final WakeSession session;

  /// Notices the light, the steps and the thing before the camera.
  final WakePhone phone;

  /// The way out, below each of them.
  final Widget aside;

  @override
  Widget build(BuildContext context) => switch (session.mission) {
    WakeMission.light => LightMission(
      session: session,
      phone: phone,
      aside: aside,
    ),
    WakeMission.walk => WalkMission(
      session: session,
      phone: phone,
      aside: aside,
    ),
    WakeMission.scan => ScanMission(
      session: session,
      phone: phone,
      aside: aside,
    ),
    WakeMission.drip => DripMission(session: session, aside: aside),
    _ => DutyMission(session: session, aside: aside),
  };
}
