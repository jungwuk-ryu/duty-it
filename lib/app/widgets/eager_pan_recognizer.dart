import 'package:flutter/gestures.dart';

/// Takes the finger from the first touch, before the page can scroll away
/// under it.
class EagerPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
