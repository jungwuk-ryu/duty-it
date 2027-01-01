import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';

/// Reads the two times somebody typed for having been called in from a
/// [standby], and says what is wrong with them when they cannot be right.
({CallOut? span, String? problem}) readCallOut(
  DutyType standby, {
  required int? left,
  required int? returned,
  List<CallOut> others = const [],
}) {
  ({CallOut? span, String? problem}) wrong(String problem) =>
      (span: null, problem: problem);

  if (left == null) return wrong('나간 시각을 넣어주세요');
  if (returned == null) return wrong('돌아온 시각을 넣어주세요');
  if (left == returned) return wrong('두 시각이 같아요');

  const day = 24 * 60;
  final from = standby.startMinute!;
  // Hours before the standby begins belong to the night it runs into.
  final start = left < from ? left + day : left;
  if (start >= from + standby.length) {
    return wrong('대기 시간 ${DutyWords.hours(standby)} 안에 나간 시각을 넣어주세요');
  }
  final length = DutyType.spanLength(left, returned);
  if (length > 12 * 60) {
    return wrong('12시간이 넘어요. 시각을 확인해 주세요');
  }
  final span = (start: start, end: start + length);
  if (others.any((other) => span.start < other.end && other.start < span.end)) {
    return wrong('이미 적은 시간과 겹쳐요');
  }
  return (span: span, problem: null);
}
