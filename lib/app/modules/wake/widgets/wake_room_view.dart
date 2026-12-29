import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/wake/wake_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// The window behind a ringing alarm, all over the page. It gets light with
/// [progress], from 0 to 1.
class WakeRoomView extends StatefulWidget {
  const WakeRoomView({
    super.key,
    required this.light,
    required this.progress,
    this.snows = false,
  });

  /// What is there before the first picture is.
  static const ground = Color(0xFF0B1236);

  final WakeLight light;
  final double progress;
  final bool snows;

  @override
  State<WakeRoomView> createState() => _WakeRoomViewState();
}

class _WakeRoomViewState extends State<WakeRoomView>
    with SingleTickerProviderStateMixin {
  /// Made of dots, it does not get smoother by more pictures than these.
  static const _pause = Duration(milliseconds: 95);

  final _picture = ValueNotifier<ui.Image?>(null);
  late final Ticker _ticker = createTicker(_tick);
  late WakeRoom _room;
  late double _shown = widget.progress;
  double _seconds = 2;
  Duration _drawnAt = Duration.zero;

  /// One picture at a time is on its way to the screen.
  bool _isDrawing = false;
  bool _isStale = false;

  @override
  void initState() {
    super.initState();
    _furnish();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moves = !MediaQuery.disableAnimationsOf(context);
    if (moves && !_ticker.isActive) {
      _drawnAt = Duration.zero;
      unawaited(_ticker.start());
    } else if (!moves) {
      _ticker.stop();
      _shown = widget.progress;
    }
    _draw();
  }

  @override
  void didUpdateWidget(WakeRoomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.light != widget.light || oldWidget.snows != widget.snows) {
      _furnish();
      _shown = widget.progress;
      _draw();
    }
    if (!_ticker.isActive && _shown != widget.progress) {
      _shown = widget.progress;
      _draw();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _picture.value?.dispose();
    _picture.dispose();
    super.dispose();
  }

  void _furnish() => _room = WakeRoom(widget.light, snows: widget.snows);

  void _tick(Duration elapsed) {
    final passed = elapsed - _drawnAt;
    if (passed < _pause || _isDrawing) return;
    _drawnAt = elapsed;
    _seconds += math.min(.25, passed.inMicroseconds / 1e6);
    final left = widget.progress - _shown;
    // The last bit takes its time: that is when 콩이 hops.
    _shown += left.abs() < .004
        ? left
        : left * (widget.progress > .9 ? .1 : .2);
    _draw();
  }

  void _draw() {
    if (_isDrawing) {
      _isStale = true;
      return;
    }
    _isDrawing = true;
    _isStale = false;
    ui.decodeImageFromPixels(
      _room.draw(_shown, _seconds).buffer.asUint8List(),
      WakeRoom.width,
      WakeRoom.height,
      ui.PixelFormat.bgra8888,
      (image) {
        _isDrawing = false;
        if (!mounted) return image.dispose();
        final last = _picture.value;
        _picture.value = image;
        last?.dispose();
        if (_isStale) _draw();
      },
    );
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _RoomPainter(
        _picture,
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
      size: Size.infinite,
    ),
  );
}

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.picture, {required this.pixelRatio})
    : super(repaint: picture);

  final ValueNotifier<ui.Image?> picture;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = WakeRoomView.ground);
    final image = picture.value;
    if (image == null) return;
    // As large as it takes to fill the page, in whole pixels of the screen, so
    // that all of its dots are alike.
    final pixels = math.max(
      size.width / WakeRoom.width,
      size.height / WakeRoom.height,
    );
    final dot = (pixels * pixelRatio - .01).ceil() / pixelRatio;
    final width = WakeRoom.width * dot;
    final height = WakeRoom.height * dot;
    double whole(double at) => (at * pixelRatio).round() / pixelRatio;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawImageRect(
        image,
        const Rect.fromLTWH(0, 0, WakeRoom.width * 1.0, WakeRoom.height * 1.0),
        Rect.fromLTWH(
          whole((size.width - width) / 2),
          // The sill stays between the time and the card.
          whole((size.height - height) * .58),
          width,
          height,
        ),
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false,
      );
  }

  @override
  bool shouldRepaint(_RoomPainter oldDelegate) =>
      oldDelegate.picture != picture || oldDelegate.pixelRatio != pixelRatio;
}
