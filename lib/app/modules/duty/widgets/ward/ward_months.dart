import 'package:duty_it/app/core/friends/ward.dart';

/// Which months of a ward there is something to see of.
abstract final class WardMonths {
  /// The first days of the first and the last of them: from the oldest roster
  /// to the next month, or whatever is further away.
  static (DateTime, DateTime) of(Ward ward, DateTime today) {
    final months = [
      DateTime.utc(today.year, today.month),
      DateTime.utc(today.year, today.month + 1),
      ...ward.months,
    ]..sort();
    return (months.first, months.last);
  }
}
