/// A day of the week, named as the server names it.
enum Weekday {
  monday('MONDAY', '월'),
  tuesday('TUESDAY', '화'),
  wednesday('WEDNESDAY', '수'),
  thursday('THURSDAY', '목'),
  friday('FRIDAY', '금'),
  saturday('SATURDAY', '토'),
  sunday('SUNDAY', '일');

  const Weekday(this.serverValue, this.shortName);

  final String serverValue;
  final String shortName;

  bool get isWeekend => this == saturday || this == sunday;

  static Weekday of(DateTime day) => values[day.weekday - 1];

  static Weekday? tryParse(Object? value) {
    for (final day in values) {
      if (day.serverValue == value) return day;
    }
    return null;
  }
}
