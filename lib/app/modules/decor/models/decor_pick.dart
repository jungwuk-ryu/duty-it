import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Something on its way from the tray to a day of the calendar.
@immutable
sealed class DecorPick {
  const DecorPick(this.hold);

  /// Where the finger is in the picture that follows it.
  final Offset hold;
}

final class ItemPick extends DecorPick {
  const ItemPick(this.item, super.hold);

  final DecorItem item;
}

final class TapePick extends DecorPick {
  const TapePick(this.pattern, super.hold);

  final TapePattern pattern;
}
