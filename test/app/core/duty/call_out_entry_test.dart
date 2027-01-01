import 'package:duty_it/app/core/duty/call_out_entry.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // From 18:00 to 08:00.
  const standby = DutyType(
    id: 'c1',
    letter: '콜',
    name: '콜 대기',
    kind: DutyKind.call,
    startMinute: 18 * 60,
    endMinute: 8 * 60,
  );
  int at(int hour, [int minute = 0]) => hour * 60 + minute;

  test('reads what was typed as minutes from the standby’s midnight', () {
    expect(readCallOut(standby, left: at(21), returned: at(23, 30)).span, (
      start: at(21),
      end: at(23, 30),
    ));
    // Over midnight, and after it: the hours belong to the night.
    expect(readCallOut(standby, left: at(23), returned: at(1)).span, (
      start: at(23),
      end: at(25),
    ));
    expect(readCallOut(standby, left: at(2), returned: at(4)).span, (
      start: at(26),
      end: at(28),
    ));
    // Coming back may take longer than the standby lasts.
    expect(readCallOut(standby, left: at(7), returned: at(9)).span, (
      start: at(31),
      end: at(33),
    ));
  });

  test('says what is wrong with it', () {
    String? problem(int? left, int? returned) =>
        readCallOut(standby, left: left, returned: returned).problem;
    expect(problem(null, at(3)), '나간 시각을 넣어주세요');
    expect(problem(at(3), null), '돌아온 시각을 넣어주세요');
    expect(problem(at(3), at(3)), '두 시각이 같아요');
    // The standby ends at eight.
    expect(problem(at(8), at(9)), contains('18:00–08:00'));
    expect(problem(at(12), at(13)), contains('18:00–08:00'));
    // 03:00 to 02:00 is a slip, not 23 hours.
    expect(problem(at(3), at(2)), contains('12시간'));
  });

  test('takes no time twice', () {
    ({int start, int end})? span(int left, int returned) => readCallOut(
      standby,
      left: left,
      returned: returned,
      others: const [(start: 26 * 60, end: 28 * 60)],
    ).span;
    expect(span(at(3), at(5)), isNull);
    expect(span(at(1), at(6)), isNull);
    // Going out again as soon as one is back is fine.
    expect(span(at(4), at(5)), isNotNull);
    expect(span(at(1), at(2)), isNotNull);
  });
}
