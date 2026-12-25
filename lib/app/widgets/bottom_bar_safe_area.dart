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

  final Widget child;

  @override
  State<BottomBarSafeArea> createState() => _BottomBarSafeAreaState();
}

class _BottomBarSafeAreaState extends State<BottomBarSafeArea> {
  static const _channel = OptionalMethodChannel(BottomBarSafeArea.channelName);

  /// Where the system was told a bar is, and whose it is: a page that replaces
  /// another shows its bar before the other one's is gone.
  static Rect? _clear;
  static _BottomBarSafeAreaState? _owner;

  double _height = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void dispose() {
    _keepClear(null);
    super.dispose();
  }

  void _update() {
    final size = MediaQuery.sizeOf(context);
    final bottom = size.height - MediaQuery.viewPaddingOf(context).bottom;
    // Tickers stop on a page that another one covers. A sheet or a dialog
    // leaves them on, and the video where it is.
    final showing = _height > 0 && TickerMode.valuesOf(context).enabled;
    _keepClear(
      showing ? Rect.fromLTRB(0, bottom - _height, size.width, bottom) : null,
    );
  }

  void _keepClear(Rect? bar) {
    if (bar == null && _owner != this) return;
    _owner = bar == null ? null : this;
    if (bar == _clear) return;
    _clear = bar;
    unawaited(
      _channel.invokeMethod<void>(
        'keepClear',
        bar == null
            ? null
            : {
                'x': bar.left,
                'y': bar.top,
                'width': bar.width,
                'height': bar.height,
              },
      ),
    );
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
