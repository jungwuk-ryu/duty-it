import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_text.dart';

/// What a posting's own words add to the deadline it was registered with.
abstract final class JobClosing {
  /// `본문에는 ‘접수 : 12.6까지’`, `채용되면 더 일찍 마감될 수 있어요`, or null when
  /// there is nothing to add.
  static String? note(JobPosting job) {
    if (job.isClosed) return null;
    if (job.deadline == null) {
      return _mayBeOver(job) ? '올라온 지 오래된 공고일 수 있어요. 아직 뽑는지 확인해 보세요.' : null;
    }
    if (otherEnd(job) case final words?) return JobText.inText(words);
    return _untilHired.hasMatch(_textOf(job)) ? '채용되면 더 일찍 마감될 수 있어요' : null;
  }

  /// The posting's own words, where they end on another day than its deadline.
  static String? otherEnd(JobPosting job) {
    final deadline = job.deadline;
    if (deadline == null || job.isClosed) return null;
    String? other;
    for (final line in _textOf(job).split('\n')) {
      if (_otherDate.hasMatch(line)) continue;
      for (final match in _until.allMatches(line)) {
        final month = int.parse(match[1] ?? match[3]!);
        final day = int.parse(match[2] ?? match[4]!);
        if (month < 1 || month > 12 || day < 1 || day > 31) continue;
        // One that is the same settles it.
        if (month == deadline.month && day == deadline.day) return null;
        other ??= JobText.quote(line, match);
      }
    }
    return other;
  }

  static String _textOf(JobPosting job) => [
    job.title,
    job.jobCont,
    job.selMthd,
    job.rcptMthd,
    job.etcHopeCont,
  ].join('\n').replaceAll('\r', '\n');

  /// Whether [job], which has no deadline, may be long over: "2022년 간호사
  /// 상시채용공고", still up on a hospital's page.
  static bool _mayBeOver(JobPosting job) {
    if ((job.daysPosted ?? 0) > 180) return true;
    final posted = job.postedAt ?? DateTime.now();
    final years = [
      for (final match in RegExp(
        r'(?<!\d)20[12]\d(?!\d)',
      ).allMatches(job.title))
        int.parse(match[0]!),
    ];
    // A year's hiring can run into the next spring.
    return years.isNotEmpty &&
        years.every((year) => posted.isAfter(DateTime(year + 1, 3)));
  }

  /// "접수기간 : 채용시까지", "적합자 채용 시 조기 마감될 수 있습니다", "수시채용"
  static final _untilHired = RegExp(
    r'(?:채용|충원)\s*(?:시|될\s*때|되면)\s*(?:까지|(?:조기\s*)?마감)|'
    r'조기\s*(?:에\s*)?(?:마감|종료)|(?:상시|수시)\s*(?:채용|모집)',
  );

  /// "접수 : '26.11.23(월)~12.6(일)까지", but not "계약직 (채용일~2027.3.31)"
  static final _until = RegExp(
    r'(?:접수|모집|공고|지원|원서|응시|제출|마감)[^\n]{0,40}?'
    '(?:[~∼〜～]\\s*$_date|$_date\\s*일?\\s*(?:\\([^)]*\\))?\\s*(?:까지|마감))',
  );
  static const _date =
      r"(?:['’‘]?(?:20)?\d\d\s*[.년/-]\s*)?(\d{1,2})\s*[.월/-]\s*(\d{1,2})(?!\d)";
  static final _otherDate = RegExp(r'면접|발표|임용|합격|계약\s*기간|채용일|근무\s*기간');
}
