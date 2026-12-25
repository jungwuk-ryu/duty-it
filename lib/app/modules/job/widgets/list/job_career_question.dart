import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_sheets.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Asks once whom the list is for, since a student, a newly licensed nurse
/// and one with experience look for different postings. The headline changes
/// it later.
class JobCareerQuestion extends StatelessWidget {
  const JobCareerQuestion({super.key, required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(
    () => AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: controller.asksCareer
          ? _Question(onAnswer: controller.answerCareer)
          : const SizedBox(width: double.infinity),
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question({required this.onAnswer});

  final ValueChanged<Set<JobCareerFilter>> onAnswer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final answers = [
      for (final (title, note, careers) in [
        ('예비 간호사', '졸업 예정이에요', {JobCareerFilter.graduate}),
        ('신규 간호사', '경력이 없어요', {JobCareerFilter.entry}),
        ('경력 간호사', '일한 적이 있어요', JobWhoSheet.experienced),
      ])
        _Answer(
          title: title,
          note: note,
          onTap: () {
            HapticFeedback.selectionClick();
            onAnswer(careers);
          },
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacks =
                constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(290);
            final question = Text(
              AppUtils.keepWords('어떤 간호사로 찾고 있나요?'),
              style: TextStyle(
                color: colors.text,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.4,
              ),
            );
            final skip = TextButton(
              onPressed: () => onAnswer(const {}),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: EdgeInsets.only(left: stacks ? 0 : 12),
                foregroundColor: colors.muted,
              ),
              child: const Text(
                '모두 볼게요',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            );
            return stacks
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: question,
                      ),
                      ...answers,
                      Center(child: skip),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      Row(
                        children: [
                          Expanded(child: question),
                          skip,
                        ],
                      ),
                      Row(
                        spacing: 8,
                        children: [
                          for (final answer in answers) Expanded(child: answer),
                        ],
                      ),
                    ],
                  );
          },
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({required this.title, required this.note, required this.onTap});

  final String title;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      child: Material(
        color: colors.canvas,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12,
                    letterSpacing: -.2,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
