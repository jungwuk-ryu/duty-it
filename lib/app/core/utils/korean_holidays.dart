/// Korea's public holidays, days off in place of others included, as the
/// Korea Astronomy and Space Science Institute sets them out for each year.
///
/// The server keeps the same list and adds the ones the government names
/// later; [learn] takes it over the list below.
abstract final class KoreanHolidays {
  static const _names = <int, Map<(int month, int day), String>>{
    2024: {
      (1, 1): '신정',
      (2, 9): '설날 연휴',
      (2, 10): '설날',
      (2, 11): '설날 연휴',
      (2, 12): '대체공휴일',
      (3, 1): '삼일절',
      (4, 10): '국회의원 선거일',
      (5, 5): '어린이날',
      (5, 6): '대체공휴일',
      (5, 15): '부처님오신날',
      (6, 6): '현충일',
      (8, 15): '광복절',
      (9, 16): '추석 연휴',
      (9, 17): '추석',
      (9, 18): '추석 연휴',
      (10, 1): '임시공휴일',
      (10, 3): '개천절',
      (10, 9): '한글날',
      (12, 25): '성탄절',
    },
    2025: {
      (1, 1): '신정',
      (1, 27): '임시공휴일',
      (1, 28): '설날 연휴',
      (1, 29): '설날',
      (1, 30): '설날 연휴',
      (3, 1): '삼일절',
      (3, 3): '대체공휴일',
      (5, 5): '어린이날·부처님오신날',
      (5, 6): '대체공휴일',
      (6, 3): '대통령 선거일',
      (6, 6): '현충일',
      (8, 15): '광복절',
      (10, 3): '개천절',
      (10, 5): '추석 연휴',
      (10, 6): '추석',
      (10, 7): '추석 연휴',
      (10, 8): '대체공휴일',
      (10, 9): '한글날',
      (12, 25): '성탄절',
    },
    // Labor Day and Constitution Day are public holidays from 2026 on.
    2026: {
      (1, 1): '신정',
      (2, 16): '설날 연휴',
      (2, 17): '설날',
      (2, 18): '설날 연휴',
      (3, 1): '삼일절',
      (3, 2): '대체공휴일',
      (5, 1): '노동절',
      (5, 5): '어린이날',
      (5, 24): '부처님오신날',
      (5, 25): '대체공휴일',
      (6, 3): '지방선거일',
      (6, 6): '현충일',
      (7, 17): '제헌절',
      (8, 15): '광복절',
      (8, 17): '대체공휴일',
      (9, 24): '추석 연휴',
      (9, 25): '추석',
      (9, 26): '추석 연휴',
      (10, 3): '개천절',
      (10, 5): '대체공휴일',
      (10, 9): '한글날',
      (12, 25): '성탄절',
    },
    2027: {
      (1, 1): '신정',
      (2, 6): '설날 연휴',
      (2, 7): '설날',
      (2, 8): '설날 연휴',
      (2, 9): '대체공휴일',
      (3, 1): '삼일절',
      (5, 1): '노동절',
      (5, 3): '대체공휴일',
      (5, 5): '어린이날',
      (5, 13): '부처님오신날',
      (6, 6): '현충일',
      (7, 17): '제헌절',
      (7, 19): '대체공휴일',
      (8, 15): '광복절',
      (8, 16): '대체공휴일',
      (9, 14): '추석 연휴',
      (9, 15): '추석',
      (9, 16): '추석 연휴',
      (10, 3): '개천절',
      (10, 4): '대체공휴일',
      (10, 9): '한글날',
      (10, 11): '대체공휴일',
      (12, 25): '성탄절',
      (12, 27): '대체공휴일',
    },
    2028: {
      (1, 1): '신정',
      (1, 26): '설날 연휴',
      (1, 27): '설날',
      (1, 28): '설날 연휴',
      (3, 1): '삼일절',
      (4, 12): '국회의원 선거일',
      (5, 1): '노동절',
      (5, 2): '부처님오신날',
      (5, 5): '어린이날',
      (6, 6): '현충일',
      (7, 17): '제헌절',
      (8, 15): '광복절',
      (10, 2): '추석 연휴',
      (10, 3): '추석·개천절',
      (10, 4): '추석 연휴',
      (10, 5): '대체공휴일',
      (10, 9): '한글날',
      (12, 25): '성탄절',
    },
  };

  static Map<int, Map<(int month, int day), String>> _learned = const {};

  /// Takes the server's list for the years it has, which knows of holidays
  /// named after this version of the app went out.
  static void learn(Map<DateTime, String> holidays) {
    final years = <int, Map<(int, int), String>>{};
    for (final MapEntry(key: day, value: name) in holidays.entries) {
      (years[day.year] ??= {})[(day.month, day.day)] = name;
    }
    _learned = years;
  }

  static Map<(int, int), String>? _of(int year) =>
      _learned[year] ?? _names[year];

  /// What [day] is called, null when it is not a holiday.
  static String? nameOf(DateTime day) => _of(day.year)?[(day.month, day.day)];

  static bool isHoliday(DateTime day) => nameOf(day) != null;

  /// Whether the holidays of [year] are known at all.
  static bool knows(int year) => _of(year) != null;

  /// A Saturday, Sunday or public holiday: a day printed in color.
  static bool isRedDay(DateTime day) =>
      day.weekday >= DateTime.saturday || isHoliday(day);
}
