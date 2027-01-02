import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Pages side by side, such as the days of a sheet, of which one is there at a
/// time and as high as what it holds. The one beside it comes in under the
/// finger, or by itself when [page] becomes another.
class TurningPages extends StatefulWidget {
  const TurningPages({
    super.key,
    required this.page,
    required this.onTurn,
    required this.builder,
  });

  /// Counts up to the right.
  final int page;
  final ValueChanged<int> onTurn;
  final Widget Function(BuildContext context, int page) builder;

  static const duration = Duration(milliseconds: 340);
  static const curve = Cubic(.32, .72, 0, 1);

  @override
  State<TurningPages> createState() => _TurningPagesState();
}

class _TurningPagesState extends State<TurningPages>
    with SingleTickerProviderStateMixin {
  /// How much of the width somebody has to move a page for it to go.
  static const _enough = .32;
  static const _fast = 240.0;

  late final _settling = AnimationController(
    vsync: this,
    duration: TurningPages.duration,
    value: 1,
  )..addStatusListener(_onSettled);
  late final _eased = CurvedAnimation(
    parent: _settling,
    curve: TurningPages.curve,
  );

  /// Where the page is as it is let go, or turned: in widths from its place.
  final _from = ValueNotifier<double>(0);

  /// The one in sight beside it: the next one, or the one that leaves.
  int? _other;

  bool _isHeld = false;

  /// How high the page before was, for the new one to grow from.
  double? _height;

  double get _place => _from.value * (1 - _eased.value);

  bool get _moves => !MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(TurningPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.page;
    if (widget.page == before) return;
    if (!_moves) return _stand();
    final box = context.findRenderObject();
    _height = box is RenderBox && box.hasSize ? box.size.height : null;
    final side = widget.page > before ? 1 : -1;
    _from.value = (_place + side).clamp(-1.0, 1.0);
    _other = before;
    _settling.forward(from: 0);
  }

  @override
  void dispose() {
    _eased.dispose();
    _settling.dispose();
    _from.dispose();
    super.dispose();
  }

  void _stand() {
    _from.value = 0;
    _other = null;
    _height = null;
    _settling.value = 1;
  }

  void _onSettled(AnimationStatus status) {
    if (status != AnimationStatus.completed || _other == null) return;
    setState(_stand);
  }

  void _onStart(DragStartDetails _) {
    // Takes hold of it wherever it is.
    _isHeld = true;
    _from.value = _place;
    _settling
      ..stop()
      ..value = 0;
  }

  void _onUpdate(DragUpdateDetails details) {
    final width = context.size?.width ?? 0;
    if (width == 0) return;
    final place = (_from.value + details.primaryDelta! / width).clamp(-1, 1);
    final next = place == 0 ? null : widget.page + (place < 0 ? 1 : -1);
    if (next != _other && _moves) {
      setState(() {
        _other = next;
        _height = null;
      });
    }
    _from.value = place.toDouble();
  }

  void _onEnd(DragEndDetails details) {
    _isHeld = false;
    final speed = details.primaryVelocity ?? 0;
    final place = _from.value;
    final isMeant = speed.abs() > _fast
        // Thrown back is not turned.
        ? place == 0 || (speed > 0) == (place > 0)
        : place.abs() > _enough;
    final side = speed.abs() > _fast ? speed : place;
    if (isMeant && side != 0) {
      widget.onTurn(widget.page + (side < 0 ? 1 : -1));
      return;
    }
    _letGo();
  }

  /// Back to its place.
  void _letGo() => _moves && _from.value != 0
      ? _settling.forward(from: 0)
      : setState(_stand);

  /// Also called for a touch that never was a drag.
  void _onCancel() {
    if (!_isHeld) return;
    _isHeld = false;
    _letGo();
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final other = _other;
    return GestureDetector(
      onHorizontalDragStart: _onStart,
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: _onEnd,
      onHorizontalDragCancel: _onCancel,
      child: ClipRect(
        child: _Growing(
          from: _height,
          way: _eased,
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              if (other != null)
                Positioned.fill(
                  key: ValueKey(other),
                  child: _placed(other, other > page ? 1 : -1, isThere: false),
                ),
              // Alone tells how high they are.
              Positioned(
                key: ValueKey(page),
                child: _placed(page, 0, isThere: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placed(int page, int side, {required bool isThere}) =>
      ExcludeSemantics(
        excluding: !isThere,
        child: IgnorePointer(
          ignoring: !isThere,
          child: AnimatedBuilder(
            animation: Listenable.merge([_eased, _from]),
            builder: (context, child) => FractionalTranslation(
              translation: Offset(_place + side, 0),
              child: child,
            ),
            // Only the one that is there tells how far it is scrolled.
            child: NotificationListener<Notification>(
              onNotification: (_) => !isThere,
              child: RepaintBoundary(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: isThere ? 1 : null,
                  child: Builder(
                    builder: (context) => widget.builder(context, page),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// As high as its child, once it has come all the way from another height.
class _Growing extends SingleChildRenderObjectWidget {
  const _Growing({required this.from, required this.way, required super.child});

  final double? from;
  final Animation<double> way;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrowing(from, way);

  @override
  void updateRenderObject(BuildContext context, _RenderGrowing renderObject) {
    renderObject.from = from;
  }
}

class _RenderGrowing extends RenderProxyBox {
  _RenderGrowing(this._from, this._way);

  final Animation<double> _way;

  double? _from;
  set from(double? value) {
    if (value == _from) return;
    _from = value;
    markNeedsLayout();
  }

  void _step() {
    if (_from != null) markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _way.addListener(_step);
  }

  @override
  void detach() {
    _way.removeListener(_step);
    super.detach();
  }

  @override
  void performLayout() {
    final child = this.child!..layout(constraints, parentUsesSize: true);
    final from = _from;
    size = constraints.constrain(
      from == null
          ? child.size
          : Size(
              child.size.width,
              lerpDouble(from, child.size.height, _way.value)!,
            ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DoubleProperty('from', _from, defaultValue: null));
  }
}
