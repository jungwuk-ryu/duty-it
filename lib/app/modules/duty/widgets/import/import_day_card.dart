import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_choices.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_words.dart';
import 'package:flutter/material.dart';

/// How a day is where it comes from, why it needs a look, and what it may be.
class DayToSettle extends StatelessWidget {
  const DayToSettle({
    super.key,
    required this.origin,
    required this.title,
    required this.reason,
    required this.choices,
  });

  final Widget origin;
  final String title;
  final String reason;
  final Widget choices;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Semantics(
        container: true,
        liveRegion: true,
        child: Row(
          spacing: 12,
          children: [
            origin,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Text(
                    AppUtils.keepWords(title),
                    semanticsLabel: title,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.3,
                      height: 1.4,
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(reason),
                    semanticsLabel: reason,
                    style: TextStyle(
                      color: context.colors.secondaryText,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      choices,
    ],
  );
}

/// One day as it is on the picture, and what it is to be.
class ImportDayCard extends StatelessWidget {
  const ImportDayCard({
    super.key,
    required this.controller,
    required this.import,
    required this.month,
    required this.day,
  });

  final DutyImportController controller;
  final DutyImport import;
  final ImportMonth month;
  final int day;

  @override
  Widget build(BuildContext context) {
    final date = month.dateOf(day);
    return DayToSettle(
      origin: _origin,
      title: DutyWords.dateWithWeekday(date),
      reason: _reason,
      choices: ImportChoices(
        types: controller.roster.usable,
        used: controller.usedTypeIds,
        selected: import.dutyOn(month, day),
        onSelected: controller.settle,
        noneLabel: controller.roster.typeOn(date) == null ? '비워 두기' : '지금 그대로',
        isNone: month.isCorrected(day) && import.dutyOn(month, day) == null,
        word: import.signOn(month, day)?.word,
      ),
    );
  }

  /// How the day is in the other calendar.
  Widget get _origin {
    final reading = month.reading;
    if (reading == null) {
      final titles = month.titlesOn(day);
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 110),
        child: titles.isEmpty
            ? const DutyTile(null, size: 48)
            : Column(
                spacing: 5,
                children: [for (final title in titles) NotePiece(title)],
              ),
      );
    }
    final cell = reading.days[day - 1].cell.box;
    return SizedBox(
      height: 64,
      width: (64 * cell.width / cell.height).clamp(36, 92),
      child: CapturePiece(
        image: controller.imageOf(month),
        box: cell,
        ground: reading.ground,
      ),
    );
  }

  /// Why it is as it is.
  String get _reason {
    final roster = controller.roster;
    final was = roster.typeOn(month.dateOf(day));
    final now = import.dutyOn(month, day);
    final isOther = was != null && now != null && now != was.id;
    final present = '지금은 ${was?.name}${KoreanParticle.isA(was?.name ?? '')}';
    if (month.isCorrected(day)) return isOther ? present : '직접 골랐어요';
    final sign = import.signOn(month, day);
    if (import.source == ImportSource.phone) {
      if (month.isUnsure(day)) return '근무가 여러 개 적혀 있어요. 어느 쪽이 맞아요?';
      if (sign == null) return isOther ? present : '캘린더에 적힌 근무가 없어요';
      if (sign.answer == null) return '하루만 있는 제목이에요. 어떤 근무예요?';
      if (sign.answer == const SignAnswer.none()) return '근무가 아닌 제목만 있어요';
      return isOther ? present : '캘린더에 이렇게 적혀 있어요';
    }
    if (month.isUnsure(day)) {
      if (sign == null && import.source == ImportSource.photo) {
        return '사진에 안 나온 날이에요';
      }
      final guess = roster.types[import.guessOn(month, day)];
      return guess == null ? '이 칸은 잘 안 보여요' : '${guess.name}처럼 보이는데 확실하지 않아요';
    }
    if (sign == null) {
      return isOther ? present : '${import.source.origin}에 표시가 안 보여요';
    }
    if (sign.answer == null) return '하루만 있는 표시예요. 어떤 근무예요?';
    if (sign.answer == const SignAnswer.none()) return '근무가 아닌 표시만 있어요';
    return isOther ? present : '이렇게 읽었어요';
  }
}
