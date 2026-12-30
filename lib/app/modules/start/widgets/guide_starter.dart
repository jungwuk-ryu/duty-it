import 'dart:async';

import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Around a calendar: brings the guide once somebody who is new to it has
/// looked at it for a moment. It never comes while they are at something.
class GuideStarter extends StatefulWidget {
  const GuideStarter({super.key, required this.child});

  /// Without a touch, on the page itself.
  static const pause = Duration(milliseconds: 1400);

  final Widget child;

  @override
  State<GuideStarter> createState() => _GuideStarterState();
}

class _GuideStarterState extends State<GuideStarter> {
  final _guide = CalendarGuide.current;
  StreamSubscription<Object?>? _settings;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_guide == null) return;
    // Somebody may say only here what they do.
    _settings = Get.find<DutyStore>().settings.listen((_) => _wait());
    _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_settings?.cancel());
    super.dispose();
  }

  void _wait() {
    _timer?.cancel();
    _timer = _guide!.isDue ? Timer(GuideStarter.pause, _start) : null;
  }

  void _start() {
    final guide = _guide!;
    if (!mounted || !guide.isDue) return;
    final isOnTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (!isOnTop || Get.isSnackbarOpen || guide.mustWait) {
      _wait();
    } else {
      guide.start();
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) {
      if (_timer?.isActive ?? false) _wait();
    },
    onPointerUp: (_) {
      if (_timer?.isActive ?? false) _wait();
    },
    child: widget.child,
  );
}
