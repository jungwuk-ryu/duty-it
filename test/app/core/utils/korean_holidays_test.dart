import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool isHoliday(int year, int month, int day) =>
      KoreanHolidays.isHoliday(DateTime.utc(year, month, day));

  test('knows holidays and the days off in place of them', () {
    expect(isHoliday(2026, 12, 25), isTrue);
    expect(isHoliday(2027, 1, 1), isTrue);
    expect(isHoliday(2027, 2, 9), isTrue, reason: 'for Lunar New Year');
    expect(isHoliday(2027, 9, 15), isTrue, reason: 'Chuseok');
    expect(isHoliday(2028, 10, 5), isTrue, reason: 'for Chuseok');
  });

  test('other days, and years not set out yet, are none', () {
    expect(isHoliday(2027, 1, 2), isFalse);
    expect(isHoliday(2027, 2, 10), isFalse);
    expect(isHoliday(2031, 1, 1), isFalse);
  });
}
