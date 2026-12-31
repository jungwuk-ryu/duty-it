import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/open_months.dart';
import 'package:flutter/widgets.dart';

/// Keeps a [month] open for as long as something shows it.
class OpenMonth extends StatefulWidget {
  const OpenMonth({
    super.key,
    required this.months,
    required this.month,
    required this.builder,
  });

  final OpenMonths months;
  final DateTime month;
  final Widget Function(BuildContext, CustomCalendarController) builder;

  @override
  State<OpenMonth> createState() => _OpenMonthState();
}

class _OpenMonthState extends State<OpenMonth> {
  late CustomCalendarController _controller = widget.months.open(widget.month);

  @override
  void didUpdateWidget(OpenMonth oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month == widget.month && oldWidget.months == widget.months) {
      return;
    }
    final before = _controller;
    _controller = widget.months.open(widget.month);
    oldWidget.months.close(before);
  }

  @override
  void dispose() {
    widget.months.close(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
