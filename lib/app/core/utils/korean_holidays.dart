/// Korea's public holidays, days off in place of others included, as the
/// Korea Astronomy and Space Science Institute sets them out for each year.
/// A holiday the government adds later is not among them.
abstract final class KoreanHolidays {
  static const _days = <int, Set<(int month, int day)>>{
    2026: {(12, 25)},
    2027: {
      ...{(1, 1), (2, 6), (2, 7), (2, 8), (2, 9), (3, 1), (5, 1), (5, 3)},
      ...{(5, 5), (5, 13), (6, 6), (7, 17), (7, 19), (8, 15), (8, 16)},
      ...{(9, 14), (9, 15), (9, 16), (10, 3), (10, 4), (10, 9), (10, 11)},
      ...{(12, 25), (12, 27)},
    },
    2028: {
      ...{(1, 1), (1, 26), (1, 27), (1, 28), (3, 1), (4, 12), (5, 1)},
      ...{(5, 2), (5, 5), (6, 6), (7, 17), (8, 15), (10, 2), (10, 3)},
      ...{(10, 4), (10, 5), (10, 9), (12, 25)},
    },
  };

  static bool isHoliday(DateTime day) =>
      _days[day.year]?.contains((day.month, day.day)) ?? false;
}
