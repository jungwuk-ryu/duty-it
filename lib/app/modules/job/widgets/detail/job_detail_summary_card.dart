import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_chip_wrap.dart';
import 'package:flutter/material.dart';

class JobDetailSummaryCard extends StatelessWidget {
  final JobPosting job;

  const JobDetailSummaryCard({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final qualificationRows = <_SummaryRow>[
      if (job.careerText != null) _SummaryRow('경력', job.careerText!),
      if (job.educationText != null) _SummaryRow('학력', job.educationText!),
    ];
    final workConditionRows = <_SummaryRow>[
      if (job.salaryText != null) _SummaryRow('임금', job.salaryText!),
      if (job.locationText.isNotEmpty) _SummaryRow('지역', job.locationText),
      if (job.distanceKm case final km?)
        _SummaryRow(
          '거리',
          '현재 위치에서 ${JobDistance.label(km)}',
          spoken: '현재 위치에서 ${JobDistance.spoken(km)}',
        ),
    ];
    final employmentRows = <_SummaryRow>[
      if (job.employmentTypeText != null)
        _SummaryRow('고용형태', job.employmentTypeText!),
    ];

    final sections =
        <_SummarySection>[
              _SummarySection(title: '지원자격', rows: qualificationRows),
              _SummarySection(title: '근무조건', rows: workConditionRows),
              _SummarySection(title: '고용형태', rows: employmentRows),
              _SummarySection(title: '복리후생', chips: job.welfareTags),
            ]
            .where(
              (section) => section.rows.isNotEmpty || section.chips.isNotEmpty,
            )
            .toList();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.colors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = constraints.maxWidth >= 600 * (scale > 1 ? scale : 1)
              ? 2
              : 1;
          return Wrap(
            spacing: 24,
            runSpacing: 20,
            children: [
              for (final section in sections)
                SizedBox(
                  width: (constraints.maxWidth - 24 * (columns - 1)) / columns,
                  child: _SummarySectionWidget(section: section),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SummarySection {
  final String title;
  final List<_SummaryRow> rows;
  final List<String> chips;

  const _SummarySection({
    required this.title,
    this.rows = const [],
    this.chips = const [],
  });
}

class _SummaryRow {
  final String label;
  final String value;

  /// What a screen reader says in place of [value].
  final String? spoken;

  const _SummaryRow(this.label, this.value, {this.spoken});
}

class _SummarySectionWidget extends StatelessWidget {
  final _SummarySection section;

  const _SummarySectionWidget({required this.section});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.title,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.60,
          ),
        ),
        const SizedBox(height: 6),
        if (section.chips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: JobDetailChipWrap(chips: section.chips),
          )
        else
          ...section.rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _labelWidth(row.label),
                    child: Text(
                      row.label,
                      style: TextStyle(
                        color: context.colors.muted,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.60,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.value,
                      semanticsLabel: row.spoken,
                      style: TextStyle(
                        color: context.colors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w300,
                        height: 1.60,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  double _labelWidth(String label) {
    return label.length <= 2 ? 42 : 64;
  }
}
