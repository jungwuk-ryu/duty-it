import 'package:flutter/widgets.dart';

/// Whether text is set so large that what stands side by side has to stack.
bool stacksForText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.35;
