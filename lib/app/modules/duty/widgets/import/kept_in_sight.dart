import 'dart:async';

import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Brings what is being looked at into sight whenever it is something else, and
/// keeps it there while what is said about it takes some of the page's room.
class KeptInSight extends StatefulWidget {
  const KeptInSight({
    super.key,
    required this.what,
    required this.bringUp,
    required this.child,
  });

  final Rx<Object?> what;

  /// Shows it on a page that is laid out by then.
  final void Function(Duration duration) bringUp;
  final Widget child;

  @override
  State<KeptInSight> createState() => _KeptInSightState();
}

class _KeptInSightState extends State<KeptInSight> {
  late final StreamSubscription<Object?> _changes;

  /// How much of the page is in sight.
  double? _sight;

  @override
  void initState() {
    super.initState();
    _changes = widget.what.listen((_) => _bringUp());
    _bringUp();
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  void _bringUp({Duration? duration}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.bringUp(duration ?? DuoMotion.durationOf(context));
      });

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    final sight = notification.metrics.viewportDimension;
    if (_sight case final before? when sight < before) {
      _bringUp(duration: Duration.zero);
    }
    _sight = sight;
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: widget.child,
      );
}
