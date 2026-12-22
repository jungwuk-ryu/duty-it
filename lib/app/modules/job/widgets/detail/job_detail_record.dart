import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:flutter/material.dart';

/// The posting's own particulars, in small print.
class JobDetailRecord extends StatelessWidget {
  const JobDetailRecord({super.key, required this.job});

  final JobPosting job;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Work24 ends the name with its code: "일반 간호사(304002)".
    final category = job.jobCategoryText?.replaceFirst(RegExp(r'\(\d+\)$'), '');
    final related = job.relatedJobText;
    final postedAt = job.postedAtText;
    final number = job.wantedAuthNoText;
    final rows = [
      if (category != null) ('직종', category),
      if (related != null && related != category) ('관련 직종', related),
      if (postedAt != null)
        (job.isPostedAtFirstSeen ? '처음 확인한 날' : '등록일', postedAt),
      if (number != null && job.showsWantedAuthNo) ('구인인증번호', number),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final style = TextStyle(color: colors.muted, fontSize: 13, height: 1.5);
    return Column(
      children: [
        Divider(height: 1, thickness: 1, color: colors.border),
        const SizedBox(height: 18),
        for (final (index, (label, value)) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 6),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 92 * MediaQuery.textScalerOf(context).scale(13) / 13,
                    child: Text(label, style: style),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: style.copyWith(color: colors.secondaryText),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
