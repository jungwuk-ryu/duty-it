import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/joined_cells.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Whom the postings are for: a nurse's years from before the first to past
/// the tenth, side by side.
class JobFilterCareerSection extends GetView<JobFilterViewController> {
  const JobFilterCareerSection({super.key});

  static String _labelOf(JobCareerFilter career) => switch (career) {
    JobCareerFilter.graduate => '예비',
    JobCareerFilter.entry || JobCareerFilter.noPreference => '신규',
    JobCareerFilter.oneToThree => '1~3년',
    JobCareerFilter.threeToFive => '3~5년',
    JobCareerFilter.fiveToTen => '5~10년',
    JobCareerFilter.tenPlus => '10년+',
  };

  static String _noteOf(Set<JobCareerFilter> careers) {
    if (careers.isEmpty) return '고르지 않으면 모두 볼게요';
    if (careers.every((career) => career.isExperienced)) {
      return '경력을 찾는 공고만 볼게요';
    }
    return careers.any((career) => career.isExperienced)
        ? '고른 경력 중 하나라도 맞는 공고를 볼게요'
        : '경력 필수 공고는 빼고 볼게요';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final careers = controller.filter.careerFilters;
    return JobFilterSection(
      title: '경력',
      note: _noteOf(careers),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const all = supportedJobFilterCareers;
          final inOneRow =
              constraints.maxWidth >=
              JoinedCells.widthFor(context, columns: all.length, ems: 3);
          final columns = inOneRow ? all.length : all.length ~/ 2;
          return JoinedCells<JobCareerFilter>(
            // The years go on from the end of a row to the next, not down.
            apartRows: inOneRow ? const {} : const {1},
            cells: [
              for (final (index, career) in all.indexed)
                JoinedCell(
                  value: career,
                  label: _labelOf(career),
                  spoken: career.isExperienced
                      ? '경력 ${JobConditionWords.years(career)}'
                      : career.displayName,
                  column: index % columns,
                  row: index ~/ columns,
                ),
            ],
            picked: careers,
            onTap: controller.toggleCareer,
          );
        },
      ),
    );
  });
}
