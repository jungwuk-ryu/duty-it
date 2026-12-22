import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:duty_it/app/widgets/fact_chip.dart';
import 'package:flutter/material.dart';

/// What one needs to apply, apart from what only helps.
class JobDetailRequirements extends StatelessWidget {
  const JobDetailRequirements({super.key, required this.requirements});

  final JobRequirements requirements;

  @override
  Widget build(BuildContext context) {
    final JobRequirements(
      :required,
      :preferred,
      :requiredText,
      :preferredText,
    ) = requirements;
    final otherwise = requirements.careerOtherwise;
    final needs = required.isNotEmpty || requiredText != null;
    final helps = preferred.isNotEmpty || preferredText != null;
    return JobDetailSection(
      part: JobDetailPart.requirements,
      headline: requirements.headline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (otherwise != null) JobDetailCaution(JobText.inText(otherwise)),
          if (otherwise != null && (needs || helps)) const SizedBox(height: 18),
          if (needs) ...[
            const JobDetailSubtitle('꼭 필요해요'),
            for (final (index, item) in required.indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
                child: _Need(item),
              ),
            if (requiredText != null) ...[
              if (required.isNotEmpty) const SizedBox(height: 10),
              ExpandableText(requiredText, lines: 6),
            ],
          ],
          if (needs && helps) const SizedBox(height: 24),
          if (helps) ...[
            const JobDetailSubtitle('있으면 좋아요'),
            if (preferred.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final item in preferred) FactChip(text: item)],
              ),
            if (preferredText != null) ...[
              if (preferred.isNotEmpty) const SizedBox(height: 10),
              ExpandableText(preferredText, lines: 6),
            ],
          ],
        ],
      ),
    );
  }
}

class _Need extends StatelessWidget {
  const _Need(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.check_rounded,
            size: 20,
            color: colors.accent,
            applyTextScaling: true,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: colors.text,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}
