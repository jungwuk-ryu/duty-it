import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Login and chat keep the page underneath ticking for their transitions.
/// Remember which page is on top even while the bar is replaced by a rail.
/// A sheet or dialog leaves that page unchanged.
class _PageObserver extends NavigatorObserver with ChangeNotifier {
  PageRoute<dynamic>? _page;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute is! PageRoute || topRoute == _page) return;
    _page = topRoute;
    notifyListeners();
  }

  bool covers(ModalRoute<dynamic>? route) =>
      _page?.isActive == true &&
      route?.navigator == navigator &&
      route != _page;
}

/// Keeps a bar clear of the system's own at the foot of the screen, and asks
/// the system to keep other apps' picture-in-picture windows off it.
class BottomBarSafeArea extends StatefulWidget {
  const BottomBarSafeArea({super.key, required this.child});

  static const channelName = 'com.dutyit.app/pip';
  static final _pages = _PageObserver();
  static NavigatorObserver get pageObserver => _pages;

  final Widget child;

  /// How far up the bar starts. Beside the home indicator of an iPhone there
  /// is room for one that floats.
  static double insetOf(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return defaultTargetPlatform == TargetPlatform.iOS
        ? math.min(inset, 16)
        : inset;
  }

  @override
  State<BottomBarSafeArea> createState() => _BottomBarSafeAreaState();
}

class _BottomBarSafeAreaState extends State<BottomBarSafeArea> {
  static const _channel = OptionalMethodChannel(BottomBarSafeArea.channelName);

  /// Where the system was told a bar is, and whose it is: a page that replaces
  /// another shows its bar before the other one's is gone.
  static Rect? _clear;
  static bool _retry = false;
  static _BottomBarSafeAreaState? _owner;

  double _height = 0;

  @override
  void initState() {
    super.initState();
    BottomBarSafeArea._pages.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void dispose() {
    BottomBarSafeArea._pages.removeListener(_update);
    _keepClear(null);
    super.dispose();
  }

  void _update() {
    final route = ModalRoute.of(context);
    // A replacement can measure its bar before this one is disposed.
    if (route?.isActive == false) return;
    final size = MediaQuery.sizeOf(context);
    final bottom = size.height - MediaQuery.viewPaddingOf(context).bottom;
    // The system keeps them off its own room by itself.
    final sunken =
        MediaQuery.paddingOf(context).bottom -
        BottomBarSafeArea.insetOf(context);
    final showing =
        _height > 0 &&
        !BottomBarSafeArea._pages.covers(route) &&
        TickerMode.valuesOf(context).enabled;
    _keepClear(
      showing
          ? Rect.fromLTRB(0, bottom - _height + sunken, size.width, bottom)
          : null,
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
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: BottomBarSafeArea.insetOf(context)),
    child: MediaQuery.removePadding(
      context: context,
      removeBottom: true,
      child: SafeArea(
        top: false,
        child: SizeReporter(
          onHeight: (height) {
            _height = height;
            _update();
          },
          child: widget.child,
        ),
      ),
    ),
  );
}
