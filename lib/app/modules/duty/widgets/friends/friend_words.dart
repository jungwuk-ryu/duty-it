import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';

/// How friends and the time with them read in Korean.
abstract final class FriendWords {
  /// `지수님`, `지수 · 수아님`, or `지수님 외 4명` where there are more than
  /// [most]. It ends in a consonant whatever the names are, so that 과, 이 and
  /// 을 follow it.
  static String names(Iterable<String> names, {int most = 3}) {
    final all = names.toList();
    if (all.length > most) return '${all.first}님 외 ${all.length - 1}명';
    return '${all.join(' · ')}님';
  }

  /// What people who came together on [day] are called until somebody gives
  /// them a name.
  static String gathering(DateTime day) => '${DutyWords.date(day)} 모임';

  static final _unnamed = RegExp(r'^\d{1,2}월 \d{1,2}일 모임$');

  /// Whether nobody gave them a name yet.
  static bool isUnnamed(String gathering) => _unnamed.hasMatch(gathering);

  /// What somebody is shown: `근무 · 쉬는 날`.
  static String sharing(Sharing sharing) {
    if (sharing.parts.isEmpty) return '아무것도 안 보여요';
    final parts = [
      for (final part in SharePart.values)
        if (sharing.shows(part)) part.label,
    ];
    return parts.length == 1 ? '${parts.single}만' : parts.join(' · ');
  }

  /// `종일`, `18:30–21:00`.
  static String free(FreeTime time) => time.isWholeDay
      ? '종일'
      : '${DutyWords.clock(time.from)}–${DutyWords.clock(time.until)}';

  /// How long that is: `하루 종일`, `2시간 30분`.
  static String howLong(FreeTime time) =>
      time.isWholeDay ? '하루 종일' : DutyWords.length(time.length);
}
