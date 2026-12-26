import 'dart:async';

import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The [SafeArea] of a bar across the bottom of the screen, which also keeps
/// videos that other apps play in picture in picture off the bar.
///
/// The system moves those clear of its own bars, but knows of one that Flutter
/// draws only when it is told.
class BottomBarSafeArea extends StatefulWidget {
  const BottomBarSafeArea({super.key, required this.child});

  static const channelName = 'com.dutyit.app/pip';
  static final pageObserver = RouteObserver<PageRoute<dynamic>>();

  final Widget child;

  @override
  State<BottomBarSafeArea> createState() => _BottomBarSafeAreaState();
}

class _BottomBarSafeAreaState extends State<BottomBarSafeArea> with RouteAware {
  static const _channel = OptionalMethodChannel(BottomBarSafeArea.channelName);

  /// Where the system was told a bar is, and whose it is: a page that replaces
  /// another shows its bar before the other one's is gone.
  static Rect? _clear;
  static bool _retry = false;
  static _BottomBarSafeAreaState? _owner;

  double _height = 0;
  PageRoute<dynamic>? _page;
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute && route != _page) {
      BottomBarSafeArea.pageObserver.unsubscribe(this);
      _page = route;
      BottomBarSafeArea.pageObserver.subscribe(this, route);
    }
    if (route?.isCurrent == true) _covered = false;
    _update();
  }

  // Login and chat keep the page underneath ticking for their transitions.
  // Only another page covers the bar, never a dialog or a bottom sheet.
  @override
  void didPushNext() {
    if (_page?.isActive != true) return;
    _covered = true;
    _keepClear(null);
  }

  @override
  void didPopNext() {
    _covered = false;
    _update();
  }

  @override
  void dispose() {
    BottomBarSafeArea.pageObserver.unsubscribe(this);
    _keepClear(null);
    super.dispose();
  }

  void _update() {
    final size = MediaQuery.sizeOf(context);
    final bottom = size.height - MediaQuery.viewPaddingOf(context).bottom;
    final showing =
        _height > 0 && !_covered && TickerMode.valuesOf(context).enabled;
    _keepClear(
      showing ? Rect.fromLTRB(0, bottom - _height, size.width, bottom) : null,
    );
  }

  void _keepClear(Rect? bar) {
    if (bar == null && _owner != null && _owner != this) return;
    _owner = bar == null ? null : this;
    if (bar == _clear && !_retry) return;
    _clear = bar;
    _retry = false;
    unawaited(_send(bar));
  }

  static Future<void> _send(Rect? bar) async {
    try {
      await _channel.invokeMethod<void>(
        'keepClear',
        bar == null
            ? null
            : {
                'x': bar.left,
                'y': bar.top,
                'width': bar.width,
                'height': bar.height,
              },
      );
    } on PlatformException {
      // PiP placement is optional. Retry on the next layout update unless
      // another request has already superseded this one.
      if (identical(_clear, bar)) _retry = true;
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SizeReporter(
      onHeight: (height) {
        _height = height;
        _update();
      },
      child: widget.child,
    ),
  );
}
