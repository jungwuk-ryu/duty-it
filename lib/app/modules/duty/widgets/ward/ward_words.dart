import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_day.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';

/// How the ward and its people read in Korean.
abstract final class WardWords {
  /// What a day of the ward is to me: `박서윤님과 함께 나이트예요`.
  ///
  /// That I am alone is only said of a roster that has everybody in it, and
  /// of a shift: nobody misses company in a course.
  static String myDay(
    WardDay day, {
    required bool isWhole,
    required DateTime now,
  }) {
    final mine = day.mine;
    final isOver = day.isOverAt(now);
    String isA(String noun) =>
        '$noun${isOver ? KoreanParticle.wasA(noun) : KoreanParticle.isA(noun)}';
    if (mine == null) return isOver ? '이날 내 근무는 없어요' : '이날 내 근무는 아직 없어요';
    if (mine.isOff) return '나는 ${isA('쉬는 날')}';
    return switch (day.withMe) {
      []
          when isWhole &&
              day.unknown.isEmpty &&
              mine.kind != DutyKind.education =>
        '${mine.name}${KoreanParticle.topic(mine.name)} ${isA('나 혼자')}',
      [] => '나는 ${isA(mine.name)}',
      final others =>
        '${FriendWords.names([for (final it in others) it.name])}과 함께 '
            '${isA(mine.name)}',
    };
  }

  /// `10명이 들어왔어요`, and who is missing.
  static (String, String?) whoIsIn(Ward ward) {
    final waiting = ward.waitingNames.length;
    final isAlone = ward.members.length == 1;
    return (
      isAlone ? '아직 나 혼자예요' : '${ward.members.length}명이 들어왔어요',
      switch (waiting) {
        0 when isAlone || ward.months.isEmpty => '같이 일하는 사람을 불러 보세요',
        0 => '모두 모였어요',
        _ => '$waiting명은 아직이에요',
      },
    );
  }

  /// `1월`, with the year where it is easily mistaken for another one.
  static String month(DateTime month, DateTime today) {
    final months = (month.year - today.year) * 12 + month.month - today.month;
    return '${months.abs() > 6 ? '${month.year}년 ' : ''}${month.month}월';
  }

  /// `724 K9P`: read out in two parts.
  static String code(String code) => code.length == WardInvite.codeLength
      ? '${code.substring(0, 3)} ${code.substring(3)}'
      : code;

  /// Who may put rosters in, for somebody who may not.
  static String whoUploads(Ward ward) => switch (ward.owner?.name) {
    final name? => '$name님이나 맡은 사람이 올리면 여기에 나와요',
    null => '맡은 사람이 올리면 여기에 나와요',
  };

  /// Why the server said no, or [otherwise] where it is nothing about the
  /// ward.
  static String problem(RequestFail fail, String otherwise) =>
      switch (fail.response?.statusCode) {
        HttpStatus.tooManyRequests => '여러 번 틀렸어요. 10분 뒤에 다시 해 주세요',
        HttpStatus.conflict ||
        HttpStatus.notFound ||
        HttpStatus.forbidden => fail.serverFail?.message ?? otherwise,
        _ => otherwise,
      };

  /// `07–15시`, `06:30–15:00`, or nothing for a duty without hours.
  static String? hours(DutyType type) => switch (DutyWords.shortHours(type)) {
    final hours? when !hours.contains(':') => '$hours시',
    final hours => hours,
  };
}
