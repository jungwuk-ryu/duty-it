import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';

/// How it reads who calls whom. Nobody is said to oversleep: an answer may
/// just not have come through.
abstract final class HelpWords {
  /// How it stands with whoever was asked, beside their name.
  static String stateOf(WakeHelperState state) => switch (state) {
    WakeHelperState.waiting => '부탁을 보냈어요. 받으면 켜져요',
    WakeHelperState.accepted => '깨워 주기로 했어요',
    WakeHelperState.unreachable => '지금은 듀잇 알림을 못 받아요',
  };

  /// The same where nobody else is named.
  static String of(WakeHelper? helper) => switch (helper?.state) {
    null => '10분 동안 답이 없으면 전화를 부탁해요',
    WakeHelperState.waiting => '${helper!.name}님이 부탁을 받으면 켜져요',
    WakeHelperState.accepted => '${helper!.name}님이 깨워 주기로 했어요',
    WakeHelperState.unreachable => '${helper!.name}님이 지금은 알림을 못 받아요',
  };

  /// Why somebody could not be asked.
  static String failed(HelpFailure failure, String name) => switch (failure) {
    HelpFailure.gone => '$name님은 이제 친구나 같은 병동 사람이 아니에요',
    HelpFailure.blocked => '차단한 사람이에요. 차단을 풀면 부탁할 수 있어요',
    HelpFailure.failed => '부탁을 보내지 못했어요. 잠시 뒤 다시 해 주세요',
  };

  /// How it stands with somebody who counts on me, at the instant [now].
  static String promise(WakeRequest request, DateTime now) {
    final (alertedAt, awakeAt) = (request.alertedAt, request.awakeAt);
    if (alertedAt == null) return '답이 없으면 알려 드릴게요';
    if (awakeAt != null) {
      return '${_clock(awakeAt)}에 일어났어요. 이제 전화하지 않아도 돼요';
    }
    final until = _clock(alertedAt);
    return request.isUrgentAt(now)
        ? '$until까지 답이 없었어요.\n전화로 한 번 깨워 주세요'
        : '$until까지 답이 없었어요';
  }

  /// `05:30`, as clocks in Korea have it.
  static String _clock(DateTime at) =>
      DutyWords.clockOf(at.toUtc().seoulWallTime);
}
