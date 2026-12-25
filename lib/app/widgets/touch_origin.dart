import 'package:flutter/widgets.dart';

/// Remembers where the latest touch began, so a screen that touch opens can
/// grow out of that spot and return to it.
class TouchOrigin extends StatelessWidget {
  const TouchOrigin({super.key, required this.child});

  final Widget child;

  static Offset? _position;
  static DateTime? _time;

  /// The latest touch's global position, if it began within [within].
  static Offset? recent({
    Duration within = const Duration(milliseconds: 1200),
  }) {
    final time = _time;
    if (time == null || DateTime.now().difference(time) > within) return null;
    return _position;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _position = event.position;
        _time = DateTime.now();
      },
      child: child,
    );
  }
}
