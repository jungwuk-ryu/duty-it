import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/modules/company/widgets/company_link_row.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:flutter/material.dart';

/// Who is hiring, for what, and until when.
class JobDetailHero extends StatelessWidget {
  const JobDetailHero({
    super.key,
    required this.job,
    required this.closingNote,
    required this.company,
    required this.onCompanyTap,
  });

  final JobPosting job;

  /// What the posting's words add to its deadline.
  final String? closingNote;

  /// The company with a page of its own, if the posting names one.
  final Company? company;
  final VoidCallback onCompanyTap;

  @override
  Widget build(BuildContext context) {
    final company = this.company;
    final name = job.companyName.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name.isNotEmpty) ...[
          CompanyLinkRow(
            company: company ?? Company(id: 0, name: name),
            about: _aboutCompany(),
            onTap: company == null ? null : onCompanyTap,
          ),
          const SizedBox(height: 14),
        ],
        Semantics(
          header: true,
          child: Text(
            AppUtils.keepWords(job.title),
            semanticsLabel: job.title,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _Deadline(job: job),
        if (closingNote case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: JobDetailCaution(note, fontSize: 13.5),
          ),
      ],
    );
  }

  String _aboutCompany() {
    final type = job.facilityType;
    final employees = job.companyEmployeeCount;
    return [
      if (type != FacilityType.other) type.displayName,
      if (employees != null) '직원 ${CompanyText.count(employees)}명',
    ].join(' · ');
  }
}

class _Deadline extends StatelessWidget {
  const _Deadline({required this.job});

  final JobPosting job;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (lead, rest) = _words();
    final count = job.recruitmentCountText;
    final others = [?rest, if (count != null) '$count 모집'];
    if (lead == null && others.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(
        children: [
          if (lead != null)
            TextSpan(
              text: lead,
              style: TextStyle(
                // Only a day to count down to stands out, as in the list.
                color: job.isClosed
                    ? colors.muted
                    : job.daysLeft == null
                    ? colors.text
                    : colors.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          TextSpan(text: '${lead == null ? '' : '  '}${others.join(' · ')}'),
        ],
      ),
      style: TextStyle(
        color: colors.secondaryText,
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        height: 1.45,
      ),
    );
  }

  /// The part that stands out, and the date after it.
  (String?, String?) _words() {
    final deadline = job.deadline;
    final left = job.daysLeft;
    final date = deadline == null
        ? null
        : [
            // Without its year, a day of next December reads as this one's.
            if (left!.abs() > 180) '${deadline.year}년 ',
            '${deadline.month}월 ${deadline.day}일',
            '(${AppUtils.weekDay2Text(deadline.weekday)})',
          ].join();
    if (job.isClosed) {
      return ('마감됐어요', date == null ? null : '$date까지');
    }
    return switch (job.closing) {
      JobCloseType.onHire => ('채용되면 바로 마감돼요', null),
      JobCloseType.ongoing => ('상시 채용이에요', null),
      _ when left == null => (null, null),
      _ => (
        switch (left) {
          0 => '오늘 마감',
          1 => '내일 마감',
          _ => 'D-$left',
        },
        '$date까지',
      ),
    };
  }
}
