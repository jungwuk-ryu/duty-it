import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/decor/models/entry_plans.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:get/get.dart';

/// What is on in any month that is asked about, loaded once it is.
class MonthsInUse {
  late final _space = Get.find<DutySpaceController>();
  late final _calendar = Get.find<CalendarViewController>();
  final _open = <DateTime, CustomCalendarController>{};

  List<CalendarEntry> entriesOn(DateTime day) {
    final month = DateTime(day.year, day.month);
    return (_open[month] ??= _space.openMonth(month)).entriesOn(day);
  }

  /// What of it is the person's own business.
  List<DayPlan> plansOn(DateTime day) => _plans(day, entriesOn(day));

  /// Those of [plansOn] that begin on [day], as the first day of a trip does.
  List<DayPlan> plansFrom(DateTime day) =>
      _plans(day, entriesOn(day).where((entry) => entry.startDay == day));

  List<DayPlan> _plans(DateTime day, Iterable<CalendarEntry> entries) =>
      EntryPlans.on(
        day,
        entries,
        keepsToBookmarks: _calendar.showsBookmarksOnly,
      );

  void close() {
    for (final controller in _open.values) {
      _space.closeMonth(controller);
    }
    _open.clear();
  }
}
