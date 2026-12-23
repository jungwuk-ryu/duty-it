import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_application.dart';
import 'package:duty_it/app/core/utils/job_closing.dart';
import 'package:duty_it/app/core/utils/job_contract.dart';
import 'package:duty_it/app/core/utils/job_duties.dart';
import 'package:duty_it/app/core/utils/job_pay.dart';
import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:duty_it/app/core/utils/job_station.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/job_welfare.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';

/// A posting read for the answers a job seeker looks for. Employers write
/// them freely, so what cannot be told for sure stays in their own words.
class JobBrief {
  const JobBrief._({
    required this.pay,
    required this.payText,
    required this.payOtherwise,
    required this.hours,
    required this.contract,
    required this.requirements,
    required this.duties,
    required this.welfare,
    required this.application,
    required this.station,
    required this.closingNote,
    required this.note,
    required this.toAsk,
    required this.inDoubt,
    required this.isBare,
  });

  final JobPay? pay;

  /// [pay] by the year or the month, unless the job is over before a year is.
  String? get payConverted =>
      pay?.period == JobPayPeriod.month && (contract?.endsWithinYear ?? false)
      ? null
      : pay?.converted;

  /// The pay in the employer's words, when they name no amount.
  final String? payText;

  /// The posting's own words, where they name another amount.
  final String? payOtherwise;
  final JobWorkHours? hours;
  final JobContract? contract;
  final JobRequirements requirements;
  final JobDuties? duties;
  final JobWelfare welfare;
  final JobApplication application;
  final JobStation? station;

  /// What the posting's words add to its deadline.
  final String? closingNote;

  /// What the employer adds at the end.
  final String? note;

  /// What the posting leaves out and an applicant has to ask about.
  final List<String> toAsk;

  /// What the posting tells in two ways, so that only the employer knows.
  final List<String> inDoubt;

  /// Whether the posting answers none of the first questions. A bookmark's or
  /// a notification's copy does not, until the whole posting loads.
  final bool isBare;

  factory JobBrief.of(JobPosting job) {
    final pay = JobPay.parse(job.salaryDescription);
    final payInWords = JobPay.otherwise(
      pay,
      '${job.jobCont}\n${job.workdayWorkhrCont}',
    );
    final payText = pay != null
        ? null
        : JobText.block(job.salaryDescription) ?? payInWords;
    final payOtherwise = payInWords == payText ? null : payInWords;
    final hours = hoursOf(job);
    final contract = JobContract.parse(
      job.employmentName.trim().isEmpty
          ? job.employmentTypeText ?? ''
          : job.employmentName,
      title: job.title,
      duties: job.jobCont,
    );
    final requirements = requirementsOf(job);
    final worksNights =
        hours?.patterns.any(
          (pattern) => const {
            JobShiftPattern.three,
            JobShiftPattern.two,
            JobShiftPattern.eveningNight,
            JobShiftPattern.allShifts,
          }.contains(pattern),
        ) ??
        false;
    final asksOffs = worksNights && !hours!.tellsOffs;
    final asksNights = worksNights && !hours!.tellsNights;
    final closingNote = JobClosing.note(job);
    return JobBrief._(
      pay: pay,
      payText: payText,
      payOtherwise: payOtherwise,
      hours: hours,
      contract: contract,
      requirements: requirements,
      duties: JobDuties.parse(
        job.jobCont,
        title: job.title,
        startsWithDepartment: job.sourceType == JobSourceType.hospital,
      ),
      welfare: JobWelfare.parse(
        insurance: job.fourIns,
        retirement: job.retirepay,
        others: job.etcWelfare,
        accessibility: job.disableCvntl,
        alsoTyped: requirements.perksText,
      ),
      application: JobApplication.parse(
        receipt: job.rcptMthd,
        selection: job.selMthd,
        documents: job.submitDoc,
      ),
      station: JobStation.parse(job.nearLine, address: job.mapSearchAddress),
      closingNote: closingNote,
      note: JobText.block(job.etcHopeCont),
      toAsk: [
        if (pay == null && !JobPay.isNamedIn(payText ?? '')) '급여 금액',
        if (hours == null)
          '근무 시간'
        else if (!hours.tellsTimes && !hours.isInDoubt)
          '정확한 근무 시간',
        if (asksOffs && asksNights)
          '한 달 오프와 나이트 개수'
        else if (asksOffs)
          '한 달 오프 개수'
        else if (asksNights)
          '한 달 나이트 개수',
        if (contract == null) '고용 형태',
        if (job.closing == JobCloseType.unknown) '마감일',
      ],
      inDoubt: [
        if (payOtherwise != null) '급여',
        if (hours?.isInDoubt ?? false) '근무 시간',
        if (requirements.careerOtherwise != null) '경력 조건',
        if (contract?.otherwise != null) '고용 형태',
        if (JobClosing.otherEnd(job) != null) '마감일',
      ],
      isBare:
          pay == null &&
          payText == null &&
          hours == null &&
          contract == null &&
          requirements.career == null &&
          job.locationText.isEmpty,
    );
  }

  /// [job]'s working hours, read with what its other fields say of them.
  static JobWorkHours? hoursOf(JobPosting job) => JobWorkHours.parse(
    job.workdayWorkhrCont,
    title: job.title,
    duties: job.jobCont,
    alsoTyped: [
      job.salaryDescription,
      job.certificate,
      job.etcPfCond,
      job.etcWelfare,
      job.etcHopeCont,
    ].join('\n'),
  );

  static JobRequirements requirementsOf(JobPosting job) =>
      JobRequirements.parse(
        career: job.careerDescription,
        education: job.educationText ?? '',
        certificate: job.certificate,
        major: job.major,
        language: job.forLang,
        computer: job.compAbl,
        preference: job.pfCond,
        otherPreference: job.etcPfCond,
        duties: job.jobCont,
      );
}
