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

  test('knows what they are called', () {
    expect(KoreanHolidays.nameOf(DateTime.utc(2026, 5, 1)), '노동절');
    expect(KoreanHolidays.nameOf(DateTime.utc(2026, 5, 25)), '대체공휴일');
    expect(KoreanHolidays.nameOf(DateTime.utc(2027, 2, 7)), '설날');
    expect(KoreanHolidays.nameOf(DateTime.utc(2027, 2, 5)), isNull);
  });

  test('weekends and holidays are printed in color', () {
    expect(KoreanHolidays.isRedDay(DateTime.utc(2026, 12, 25)), isTrue);
    expect(KoreanHolidays.isRedDay(DateTime.utc(2026, 12, 26)), isTrue);
    expect(KoreanHolidays.isRedDay(DateTime.utc(2026, 12, 28)), isFalse);
  });

  test('takes over what the server knows for the years it has', () {
    addTearDown(() => KoreanHolidays.learn(const {}));
    KoreanHolidays.learn({
      DateTime.utc(2027, 1, 1): '신정',
      DateTime.utc(2027, 3, 3): '임시공휴일',
    });
    expect(isHoliday(2027, 3, 3), isTrue);
    expect(isHoliday(2027, 2, 7), isFalse, reason: 'the server left it out');
    expect(isHoliday(2028, 1, 1), isTrue, reason: 'it says nothing of 2028');
    expect(KoreanHolidays.knows(2029), isFalse);
  });

  test('other days, and years not set out yet, are none', () {
    expect(isHoliday(2027, 1, 2), isFalse);
    expect(isHoliday(2027, 2, 10), isFalse);
    expect(isHoliday(2031, 1, 1), isFalse);
  });
}
