import 'package:duty_it/app/core/plans/plan.dart';

/// When the phone's calendar reminds of an appointment.
enum PlanReminder {
  none('없음'),
  hourBefore('1시간 전'),
  eveningBefore('전날 저녁 8시');

  const PlanReminder(this.label);

  final String label;

  static PlanReminder? fromName(Object? name) =>
      values.where((reminder) => reminder.name == name).firstOrNull;

  /// How many minutes before [plan] begins it comes, null for never. One that
  /// takes whole days begins with the midnight of the first.
  int? minutesBefore(Plan plan) => switch (this) {
    none => null,
    hourBefore => plan.isAllDay ? null : 60,
    eveningBefore => (plan.start ?? 0) + 4 * 60,
  };

  /// Those that are still to come for [plan], and to go without.
  static List<PlanReminder> of(Plan plan, {required DateTime now}) => [
    none,
    for (final reminder in values)
      if (reminder.minutesBefore(plan) case final minutes?
          when plan.from.subtract(Duration(minutes: minutes)).isAfter(now))
        reminder,
  ];
}
