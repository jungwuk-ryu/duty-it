import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/material.dart';

/// Lays the page of a ringing alarm over the whole app, whatever is open in it
/// and whoever is signed in. It lies above all of it, so that nobody waits for
/// the app to start before they can turn an alarm off. For an iPhone: there
/// the app itself is opened by an alarm, while Android has a page of its own.
class WakeLayer extends StatefulWidget {
  const WakeLayer({
    super.key,
    required this.watch,
    required this.onOpenRoster,
    this.line,
    required this.child,
  });

  final WakeWatch watch;
  final VoidCallback onOpenRoster;
  final WakeLine? line;
  final Widget child;

  @override
  State<WakeLayer> createState() => _WakeLayerState();
}

class _WakeLayerState extends State<WakeLayer>
    with SingleTickerProviderStateMixin {
  late final _session = WakeSession(widget.watch);
  late final _enters = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: _session.call == null ? 0 : 1,
  );
  late bool _isShown = _session.call != null;

  @override
  void initState() {
    super.initState();
    _session.addListener(_follow);
  }

  @override
  void dispose() {
    _session.dispose();
    _enters.dispose();
    super.dispose();
  }

  void _follow() {
    final isShown = _session.call != null;
    if (isShown == _isShown) return;
    setState(() => _isShown = isShown);
    if (!isShown) {
      // What lies under it has been waiting.
      _enters.value = 0;
      return;
    }
    // Nobody goes on typing behind it.
    FocusManager.instance.primaryFocus?.unfocus();
    final features = View.of(context).platformDispatcher.accessibilityFeatures;
    if (features.disableAnimations) {
      _enters.value = 1;
    } else {
      _enters.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    fit: StackFit.expand,
    children: [
      ExcludeFocus(
        excluding: _isShown,
        child: ExcludeSemantics(
          excluding: _isShown,
          child: TickerMode(enabled: !_isShown, child: widget.child),
        ),
      ),
      if (_isShown) _page,
    ],
  );

  /// Nothing is above it that tells of the window or the language.
  Widget get _page => MediaQuery.fromView(
    view: View.of(context),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: FadeTransition(
        opacity: _enters.drive(CurveTween(curve: Curves.easeOut)),
        child: ScaleTransition(
          scale: _enters.drive(
            Tween(
              begin: 1.04,
              end: 1.0,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: WakeView(
            session: _session,
            phone: widget.watch.phone,
            onClose: _session.close,
            onOpenRoster: () {
              _session.close();
              widget.onOpenRoster();
            },
            line: widget.line,
          ),
        ),
      ),
    ),
  );
}
