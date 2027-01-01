import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/services/duty/phone_look.dart';

/// The months something on a page shows, each loaded once however many show
/// it.
class OpenMonths {
  OpenMonths({this._lookAt});

  final PhoneLook Function(List<dcp.Event> events)? _lookAt;
  final _open = <DateTime, _OpenMonth>{};

  Iterable<CustomCalendarController> get all =>
      _open.values.map((open) => open.controller);

  /// Every month that is opened is to be closed again.
  CustomCalendarController open(DateTime month) {
    final open = _open.putIfAbsent(
      DateTime(month.year, month.month),
      () => _OpenMonth(
        CustomCalendarController(
          DateTime(month.year, month.month),
          lookAt: _lookAt,
        )..init(),
      ),
    );
    open.users++;
    return open.controller;
  }

  void close(CustomCalendarController controller) {
    final open = _open[controller.calendarMonth];
    if (open == null || open.controller != controller) return;
    if (--open.users > 0) return;
    _open.remove(controller.calendarMonth);
    controller.dispose();
  }

  void dispose() {
    for (final open in _open.values) {
      open.controller.dispose();
    }
    _open.clear();
  }
}

class _OpenMonth {
  _OpenMonth(this.controller);

  final CustomCalendarController controller;
  int users = 0;
}
