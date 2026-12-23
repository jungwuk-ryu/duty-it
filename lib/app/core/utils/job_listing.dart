import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_closing.dart';
import 'package:duty_it/app/core/utils/job_label.dart';
import 'package:duty_it/app/core/utils/job_newcomers.dart';
import 'package:duty_it/app/core/utils/job_pay.dart';
import 'package:duty_it/app/core/utils/job_roster.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';

/// What a list tells of a posting before it is opened: its shifts, its pay,
/// who can apply and until when.
class JobListing {
  JobListing._(this.job);

  final JobPosting job;

  static final _cache = Expando<JobListing>();

  static JobListing of(JobPosting job) => _cache[job] ??= JobListing._(job);

  /// About as many postings as can be read before the screen misses a frame.
  /// Whoever reads more lets it draw in between.
  static const int perFrame = 10;

  /// Who hires, by the name people know it by.
  late final String employer = WidgetText.organization(job.companyName);

  /// What the posting calls itself, without the employer's name in front and
  /// a bracket the name leaves behind: "한빛의원) 간호사 모집".
  late final String title = WidgetText.eventTitle(
    job.title,
    employer,
  ).replaceFirst(_strayBracket, '');

  static final _strayBracket = RegExp(r'^[)\]>】）]\s*(?=\S)');

  JobRoster get roster => JobRoster.of(job);
  JobNewcomers get newcomers => JobNewcomers.of(job);

  /// `월 280~320만원`, `시급 12,000원`, or the employer's own words where they
  /// name an amount. Null when nobody can tell what it pays.
  late final String? pay = _pay;

  /// Whether the posting names another pay in its own words.
  late final bool isPayInDoubt =
      _registeredPay != null &&
      JobPay.otherwise(
            _registeredPay,
            '${job.jobCont}\n${job.workdayWorkhrCont}',
          ) !=
          null;

  late final JobPay? _registeredPay = JobPay.parse(job.salaryDescription);

  /// Longer than this, an employer's words on pay are for the posting's page.
  static const _shortWords = 28;

  String? get _pay {
    final pay = _registeredPay;
    if (pay != null) {
      final period = switch (pay.period) {
        JobPayPeriod.year => '연',
        JobPayPeriod.month => '월',
        JobPayPeriod.day || JobPayPeriod.hour => pay.period.label,
      };
      return '$period ${pay.amount}';
    }
    final words = job.salaryText;
    return words != null &&
            words.length <= _shortWords &&
            JobPay.isNamedIn(words)
        ? words
        : null;
  }

  /// Until when one can apply: `오늘 마감`, `3일 뒤 마감`, `채용 시 마감`.
  JobLabel get deadline {
    if (job.isClosed) return ('마감된 공고', JobLabelTone.missing);
    if (JobClosing.otherEnd(job) != null) {
      return ('마감일 확인 필요', JobLabelTone.unsure);
    }
    if (job.deadline?.seoulWallTime case final day?) {
      return switch (job.daysLeft!) {
        0 => ('오늘 마감', JobLabelTone.urgent),
        1 => ('내일 마감', JobLabelTone.urgent),
        final days && <= 3 => ('$days일 뒤 마감', JobLabelTone.urgent),
        final days && < 10 => ('$days일 뒤 마감', JobLabelTone.plain),
        _ => ('${day.month}월 ${day.day}일 마감', JobLabelTone.plain),
      };
    }
    if (JobClosing.mayBeOver(job) || newcomers.isPast) {
      return ('오래된 공고일 수 있어요', JobLabelTone.unsure);
    }
    return switch (job.closing) {
      JobCloseType.onHire => ('채용 시 마감', JobLabelTone.plain),
      JobCloseType.ongoing => ('상시 채용', JobLabelTone.plain),
      JobCloseType.fixed ||
      JobCloseType.unknown => ('마감일 미등록', JobLabelTone.missing),
    };
  }
}
