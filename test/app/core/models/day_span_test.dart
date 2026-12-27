import 'package:duty_it/app/core/models/day_span.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // As the app has today: midnight UTC of the day in Korea.
  final today = DateTime.utc(2026, 12, 28);
  DateTime day(int year, int month, int day) => DateTime(year, month, day);

  test('is said the way one would', () {
    for (final (from, to, words) in [
      (null, null, null),
      (day(2027, 1, 1), day(2027, 1, 31), '1월'),
      (day(2026, 12, 1), day(2027, 2, 28), '12월~2월'),
      (day(2027, 1, 10), day(2027, 1, 20), '1월 10일~20일'),
      (day(2026, 12, 30), day(2027, 1, 3), '12월 30일~1월 3일'),
      (day(2027, 1, 10), day(2027, 1, 10), '1월 10일'),
      (day(2026, 12, 28), day(2026, 12, 28), '오늘'),
      (day(2026, 12, 29), day(2026, 12, 29), '내일'),
      (day(2027, 1, 10), null, '1월 10일 이후'),
      (day(2026, 12, 28), null, '오늘 이후'),
      (null, day(2027, 1, 20), '1월 20일까지'),
      // Not the whole month.
      (day(2027, 1, 1), day(2027, 1, 30), '1월 1일~30일'),
      (day(2027, 1, 1), null, '1월 1일 이후'),
    ]) {
      expect((from: from, to: to).words(today: today), words);
    }
  });

  test('names the year where the month alone would be another one', () {
    for (final (from, to, words) in [
      // The month before this one, or the same one next year?
      (day(2026, 11, 1), day(2026, 11, 10), '2026년 11월 1일~10일'),
      (day(2026, 11, 1), day(2026, 11, 30), '2026년 11월'),
      (day(2026, 11, 20), day(2027, 1, 5), '2026년 11월 20일~2027년 1월 5일'),
      (day(2027, 11, 30), day(2027, 11, 30), '11월 30일'),
      (day(2027, 12, 1), day(2027, 12, 31), '2027년 12월'),
      (day(2027, 3, 1), day(2028, 2, 29), '2027년 3월~2028년 2월'),
      (day(2028, 1, 1), day(2028, 3, 31), '2028년 1월~3월'),
      (day(2025, 5, 2), null, '2025년 5월 2일 이후'),
      (null, day(2028, 4, 9), '2028년 4월 9일까지'),
    ]) {
      expect((from: from, to: to).words(today: today), words);
    }
  });

  group('filled in by months', () {
    final months = DaySpanMonths.ahead(today, 6);
    final [december, january, february, march, april, may] = months;

    test('they go on from this one over the turn of the year', () {
      expect(december, day(2026, 12, 1));
      expect(january, day(2027, 1, 1));
      expect(may, day(2027, 5, 1));
    });

    test('has the months it is all of', () {
      Set<DateTime> covered(DateTime? from, DateTime? to) =>
          (from: from, to: to).covered(months);
      expect(covered(null, null), isEmpty);
      expect(covered(january, day(2027, 2, 28)), {january, february});
      expect(covered(day(2027, 1, 10), day(2027, 2, 27)), isEmpty);
      expect(covered(day(2027, 1, 10), null), {february, march, april, may});
      expect(covered(null, day(2027, 1, 31)), {december, january});
      expect(covered(day(2026, 11, 1), day(2026, 11, 30)), isEmpty);
    });

    /// What is left of [period] after tapping [taps] one after the other.
    DaySpan after(
      List<DateTime> taps, [
      DaySpan period = DaySpanWords.anyDay,
    ]) => taps.fold(
      period,
      (period, month) => period.togglingMonth(month, months),
    );

    test('goes from one month to another without a gap', () {
      expect(after([january]), (from: january, to: day(2027, 1, 31)));
      expect(after([january, january]), DaySpanWords.anyDay);
      expect(after([january, march]), (from: january, to: day(2027, 3, 31)));
      expect(after([march, january]), (from: january, to: day(2027, 3, 31)));
    });

    test('gives a month at either end back, and starts over in between', () {
      const all = 5;
      final picked = [january, may];
      expect(after(picked).covered(months), hasLength(all));
      expect(after([...picked, january]), (
        from: february,
        to: day(2027, 5, 31),
      ));
      expect(after([...picked, may]), (from: january, to: day(2027, 4, 30)));
      expect(after([...picked, march]), (from: march, to: day(2027, 3, 31)));
    });

    test('takes days picked one by one for a start', () {
      // Nothing is filled in yet, so the month is a new pick.
      expect(after([march], (from: day(2027, 1, 10), to: day(2027, 1, 20))), (
        from: march,
        to: day(2027, 3, 31),
      ));
      final open = (from: day(2027, 1, 10), to: null);
      expect(after([january], open), (from: january, to: null));
      expect(after([may], open), (
        from: day(2027, 1, 10),
        to: day(2027, 4, 30),
      ));
      expect(after([march], (from: null, to: day(2027, 1, 31))), (
        from: null,
        to: day(2027, 3, 31),
      ));
      expect(after([december], (from: null, to: day(2027, 1, 31))), (
        from: january,
        to: day(2027, 1, 31),
      ));
    });
  });
}
