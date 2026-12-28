import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';

enum PlanKind { appointment, event, deadline, interview, result, firstDay }

/// Something somebody has on a day apart from a duty: their own, or something
/// they bookmarked.
typedef DayPlan = ({PlanKind kind, String title});

/// What a living item is up to, read from the day it stands on.
abstract final class ItemPoses {
  /// By the duty of the day. It changes along with the roster.
  static ItemPose onRoster(DateTime day, DutyRoster roster) {
    final type = roster.typeOn(day);
    return switch (type?.kind) {
      DutyKind.day => ItemPose.day,
      DutyKind.evening => ItemPose.evening,
      DutyKind.night => ItemPose.night,
      DutyKind.education => ItemPose.study,
      DutyKind.call => ItemPose.call,
      DutyKind.off => roster.isRecovery(day) ? ItemPose.sleep : ItemPose.free,
      // Nobody takes sick leave to go on a trip.
      DutyKind.leave =>
        _toRest.hasMatch(type!.name) ? ItemPose.sleep : ItemPose.trip,
      DutyKind.unknown || null => ItemPose.free,
    };
  }

  static final _toRest = RegExp('병가|수면|질병|공상');

  /// By what else is on, for people without a roster.
  static ItemPose onPlans(
    DateTime day,
    List<DayPlan> Function(DateTime day) plansOn,
  ) {
    final plans = plansOn(day);
    bool own(List<DayPlan> plans, RegExp words) => plans.any(
      (plan) => plan.kind == PlanKind.appointment && words.hasMatch(plan.title),
    );
    bool has(PlanKind kind) => plans.any((plan) => plan.kind == kind);

    if (own(plans, _trips)) return ItemPose.trip;
    if (own(plans, _exams)) return ItemPose.study;
    if (has(PlanKind.firstDay) || has(PlanKind.interview)) return ItemPose.day;
    if (own(plansOn(DutyRoster.dayAfter(day)), _exams)) return ItemPose.night;
    if (own(plans, _practice)) return ItemPose.day;
    if (has(PlanKind.deadline) || has(PlanKind.result)) return ItemPose.call;
    if (has(PlanKind.event)) return ItemPose.evening;
    if (KoreanHolidays.isHoliday(day)) return ItemPose.sleep;
    if (day.weekday >= DateTime.saturday) return ItemPose.free;
    return ItemPose.study;
  }

  static final _trips = RegExp('여행|방학|휴가');
  static final _exams = RegExp('시험|고사|국시|퀴즈|평가');
  static final _practice = RegExp('실습|교육|오리엔테이션');
}
