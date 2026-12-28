import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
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
    final questions = import.questions;
    final left = questions.where((sign) => sign.answer == null).length;
    final sign = import.source.sign;
    return QuestionPage(
      title: '$sign 알려주기',
      question: questions.length == 1
          ? '이 $sign${KoreanParticle.topic(sign)} 어떤 근무예요?'
          : '이 $sign들은 어떤 근무예요?',
      note: import.recognized.isEmpty
          ? '한 번 알려주면 다음부터는 기억해요'
          : '모르는 것만 물어볼게요. 다음부터는 기억해요',
      sectionGap: 14,
      sections: [
        for (final sign in questions)
          _Question(
            key: ObjectKey(sign),
            controller: controller,
            import: import,
            sign: sign,
          ),
      ],
      button: AppNormalButton(
        text: switch (left) {
          0 => '달력으로 확인하기',
          1 => '하나만 알려주세요',
          _ => '$left가지를 알려주세요',
        },
        enabled: left == 0,
        onTap: controller.check,
      ),
      onBack: controller.back,
    );
  });
}

class _Question extends StatelessWidget {
  const _Question({
    super.key,
    required this.controller,
    required this.import,
    required this.sign,
  });

  final DutyImportController controller;
  final DutyImport import;
  final ImportSign sign;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final answer = sign.answer;
    final type = controller.roster.types[answer?.typeId];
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
                ImportSignPiece(controller: controller, sign: sign),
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
                        _places,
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
            controller: controller,
            selected: answer?.typeId,
            onSelected: (typeId) => controller.answer(
              sign,
              typeId == null
                  ? const SignAnswer.none()
                  : SignAnswer.duty(typeId),
            ),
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

  /// A few of the days to find it on.
  String get _places {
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
