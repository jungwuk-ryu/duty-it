import 'package:flutter/material.dart';

/// At the foot of a list whose next page is still to come. It is there long
/// before anybody scrolls down to it, and turns only once it can be seen.
/// Anything that turns, even out of sight, has the phone draw its whole screen
/// at every frame.
class NextPageSpinner extends StatefulWidget {
  const NextPageSpinner({super.key});

  @override
  State<NextPageSpinner> createState() => _NextPageSpinnerState();
}

class _NextPageSpinnerState extends State<NextPageSpinner> {
  ScrollPosition? _position;
  bool _isSeen = false;
  bool _isLooking = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.sizeOf(context);
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_look);
      _position = position?..addListener(_look);
    }
    _look();
  }

  @override
  void didUpdateWidget(NextPageSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _look();
  }

  @override
  void dispose() {
    _position?.removeListener(_look);
    super.dispose();
  }

  /// Once everything is in its place.
  void _look() {
    if (_isLooking) return;
    _isLooking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isLooking = false;
      if (!mounted) return;
      final isSeen = _isOnScreen;
      if (isSeen != _isSeen) setState(() => _isSeen = isSeen);
    });
  }

  bool get _isOnScreen {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final page = _position?.context.storageContext.findRenderObject();
    if (page is! RenderBox || !page.hasSize) return true;
    final top = box.localToGlobal(Offset.zero, ancestor: page).dy;
    return top < page.size.height && top + box.size.height > 0;
  }

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: _isSeen,
    child: const Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator.adaptive(),
        ),
      ),
    ),
  );
}
