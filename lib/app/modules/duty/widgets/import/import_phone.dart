import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What is looked at in the phone's calendar, before the phone is asked
/// whether that is all right.
class ImportPhone extends StatelessWidget {
  const ImportPhone({super.key, required this.controller});

  final DutyImportController controller;

  static const _promises = [
    '제목과 날짜만 봐요. 메모와 장소는 읽지 않아요',
    '자주 나오는 짧은 제목을 근무로 봐요',
    '캘린더는 고치거나 지우지 않아요',
  ];

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final import = controller.import;
    final isRefused = controller.isRefused.value;
    final colors = context.colors;
    return QuestionPage(
      title: '폰 캘린더에서 찾기',
      question: '폰 캘린더에서 찾기',
      note: '적어 둔 근무를 찾아 옮겨요',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(
            problem,
            icon: isRefused
                ? Icons.lock_outline_rounded
                : Icons.event_busy_rounded,
          ),
        if (import != null && import.isFromPhone)
          ImportResume(import: import, onTap: controller.resume),
        _Scene(today: controller.today),
        Column(
          spacing: 10,
          children: [for (final promise in _promises) _Promise(promise)],
        ),
        if (controller.isAllowed.value == false && !isRefused)
          Text(
            AppUtils.keepWords('폰이 캘린더를 봐도 되는지 한 번 물어봐요'),
            semanticsLabel: '폰이 캘린더를 봐도 되는지 한 번 물어봐요',
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.55),
          ),
        RecordLink(
          icon: Icons.photo_library_outlined,
          title: '캡처로 옮겨오기',
          note: '근무가 다른 달력 앱에 있다면',
          onTap: controller.usePictures,
        ),
      ],
      button: AppNormalButton(
        text: isRefused ? '설정에서 허락하기' : '캘린더에서 찾기',
        loading: controller.isSearching.value,
        onTap: controller.search,
      ),
      onBack: controller.leaveStep,
    );
  });
}

/// A few days of a phone's calendar, and what becomes of each.
class _Scene extends StatelessWidget {
  const _Scene({required this.today});

  /// Shown with the days of its week.
  final DateTime today;

  static const _events = [
    (1, '데이', 'D'),
    (2, '데이', 'D'),
    (4, '저녁 약속', null),
    (5, 'N', 'N'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: colors.subtleSurface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Column(
            children: [
              for (final (index, (weekday, title, duty)) in _events.indexed)
                Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  decoration: index == 0
                      ? null
                      : BoxDecoration(
                          border: Border(top: BorderSide(color: colors.border)),
                        ),
                  child: Row(
                    children: [
                      SizedBox(width: 50, child: _day(context, weekday)),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: NotePiece(title, isDuty: duty != null),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (DutyType.builtInById[duty] case final type?) ...[
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: colors.muted,
                        ),
                        const SizedBox(width: 10),
                        DutyTile(type, size: 34),
                      ] else
                        Text(
                          '약속은 그대로',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _day(BuildContext context, int weekday) {
    final colors = context.colors;
    final day = DateTime.utc(
      today.year,
      today.month,
      today.day - today.weekday % 7 + weekday,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${day.day}',
            style: TextStyle(
              color: colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: ' ${AppUtils.weekDay2Text(day.weekday)}',
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Promise extends StatelessWidget {
  const _Promise(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 9,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(
          Icons.check_rounded,
          size: 20,
          color: DutyColors.of(context).ok,
        ),
      ),
      Expanded(
        child: Text(
          AppUtils.keepWords(text),
          semanticsLabel: text,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: -.2,
            height: 1.45,
          ),
        ),
      ),
    ],
  );
}
