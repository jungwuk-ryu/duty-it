import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_choices.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_sign_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_words.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The signs only the person can explain, a card for each.
class ImportQuestions extends StatelessWidget {
  const ImportQuestions({super.key, required this.controller});

  final DutyImportController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final import = controller.import;
    // On its way out there is nothing left to ask.
    if (import == null) return const SizedBox.expand();
    return SignQuestions(
      noun: import.source.sign,
      isFirst: import.recognized.isEmpty,
      questions: [
        for (final sign in import.questions)
          SignQuestion(
            key: ObjectKey(sign),
            piece: ImportSignPiece(controller: controller, sign: sign),
            sign: sign,
            where: _placesOf(import, sign),
            types: controller.roster.usable,
            used: controller.usedTypeIds,
            onAnswer: (answer) => controller.answer(sign, answer),
          ),
      ],
      doneLabel: '달력으로 확인하기',
      onDone: controller.check,
      onBack: controller.back,
    );
  });

  /// A few of the days to find it on.
  static String _placesOf(DutyImport import, ImportSign sign) {
    const most = 3;
    final month = sign.month;
    final days = import.daysWith(sign);
    return [
      // A month that is only a guess is asked for later.
      if (month.isMonthSure) '${month.month.month}월 ',
      '${days.take(most).join(', ')}일',
      if (sign.count > most) ' 등',
    ].join();
  }
}

/// Asks what signs stand for, all of them at once.
class SignQuestions extends StatelessWidget {
  const SignQuestions({
    super.key,
    required this.noun,
    required this.isFirst,
    required this.questions,
    required this.doneLabel,
    required this.onDone,
    required this.onBack,
  });

  /// What they are called.
  final String noun;

  /// Whether not one of them explained itself.
  final bool isFirst;
  final List<SignQuestion> questions;
  final String doneLabel;
  final VoidCallback onDone;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final left = questions.where((it) => it.sign.answer == null).length;
    return QuestionPage(
      title: '$noun 알려주기',
      question: questions.length == 1
          ? '이 $noun${KoreanParticle.topic(noun)} 어떤 근무예요?'
          : '이 $noun들은 어떤 근무예요?',
      note: isFirst ? '한 번 알려주면 다음부터는 기억해요' : '모르는 것만 물어볼게요. 다음부터는 기억해요',
      sectionGap: 14,
      sections: questions,
      button: AppNormalButton(
        text: switch (left) {
          0 => doneLabel,
          1 => '하나만 알려주세요',
          _ => '$left가지를 알려주세요',
        },
        enabled: left == 0,
        onTap: onDone,
      ),
      onBack: onBack,
    );
  }
}

/// A sign, and the duties it may stand for.
class SignQuestion extends StatelessWidget {
  const SignQuestion({
    super.key,
    required this.piece,
    required this.sign,
    required this.where,
    required this.types,
    required this.used,
    required this.onAnswer,
  });

  /// What it looks like.
  final Widget piece;
  final SeenSign sign;

  /// Where to find it.
  final String where;
  final List<DutyType> types;
  final Set<String> used;
  final ValueChanged<SignAnswer> onAnswer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final answer = sign.answer;
    final type = types.where((type) => type.id == answer?.typeId).firstOrNull;
    return DutyCardFrame(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          MergeSemantics(
            child: Row(
              spacing: 13,
              children: [
                piece,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Text(
                        switch ((answer, type)) {
                          (null, _) => '${sign.count}칸에 있어요',
                          (_, null) => '근무가 아니에요',
                          (_, final type?) =>
                            '${type.name}${KoreanParticle.by(type.name)} '
                                '읽을게요',
                        },
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        where,
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                if (answer != null)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 26,
                    color: DutyColors.of(context).ok,
                  ),
              ],
            ),
          ),
          ImportChoices(
            types: types,
            used: used,
            selected: answer?.typeId,
            onSelected: (typeId) => onAnswer(SignAnswer.of(typeId)),
            noneLabel: '근무가 아니에요',
            isNone: answer == const SignAnswer.none(),
            hint: sign.hint,
            word: sign.word,
            isNamed: true,
          ),
        ],
      ),
    );
  }
}
