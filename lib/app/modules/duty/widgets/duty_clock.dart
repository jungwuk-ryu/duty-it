import 'dart:async';

import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Builds what depends on the time again as each minute begins. It rests while
/// the app is out of sight and catches up when it returns.
class DutyClock extends StatefulWidget {
  const DutyClock({super.key, required this.builder, this.read});

  /// Gets Korea's wall clock.
  final Widget Function(BuildContext context, DateTime now) builder;

  /// Tells it where there is no duty space to ask.
  final DateTime Function()? read;

  @override
  State<DutyClock> createState() => _DutyClockState();
}

class _DutyClockState extends State<DutyClock> {
  late final _readNow = widget.read ?? Get.find<DutySpaceController>().readNow;
  late DateTime _now = _readNow();
  late final AppLifecycleListener _lifecycle;
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: _catchUp,
      onHide: () => _next?.cancel(),
    );
    _wait();
  }

  void _catchUp() {
    setState(() => _now = _readNow());
    _wait();
  }

  void _wait() {
    _next?.cancel();
    final passed = Duration(
      seconds: _now.second,
      milliseconds: _now.millisecond,
    );
    // A little into the minute, so that it has begun for certain.
    _next = Timer(
      const Duration(minutes: 1, milliseconds: 50) - passed,
      _catchUp,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _next?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}
