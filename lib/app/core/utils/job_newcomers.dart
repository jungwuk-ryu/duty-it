import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';

/// What a posting says to a nurse who has not worked yet: whether it takes
/// them, whether they can apply before they graduate, and which year's new
/// nurses it is after. What it leaves out stays unknown.
class JobNewcomers {
  const JobNewcomers({
    this.career,
    this.careerOtherwise,
    this.takesNewcomers,
    this.takesGraduates,
    this.takesLicensed = false,
    this.isRecruitment = false,
    this.classOf,
    this.isInDoubt = false,
  });

  /// Whom the posting takes by experience, as registered.
  final JobCareer? career;

  /// What its text asks for where that is something else.
  final String? careerOtherwise;

  /// Null when the posting does not say, or says both.
  final bool? takesNewcomers;

  /// Whether students about to graduate can apply. Null when the posting does
  /// not say.
  final bool? takesGraduates;

  /// Whether it names nurses who hold the licence already.
  final bool takesLicensed;

  /// Whether it is out for new nurses, as in "2027년 신규 간호사 모집", and does
  /// not only take them too.
  final bool isRecruitment;

  /// The year of the new nurses it is after: `2027` for those who graduate in
  /// February 2027.
  final int? classOf;

  /// Whether the posting tells of the experience it needs in two ways.
  final bool isInDoubt;

  static final _cache = Expando<JobNewcomers>();

  static JobNewcomers of(JobPosting job) => _cache[job] ??= _read(job);

  /// The class that is looking for its first job now. Nursing students sit
  /// the national exam in January and graduate in February.
  static int get currentClass {
    final now = JobPostingX.now;
    return now.month >= 3 ? now.year + 1 : now.year;
  }

  /// Whether the posting is for a year's new nurses that has gone by, as one
  /// left on a hospital's page can be.
  bool get isPast {
    final year = classOf;
    if (year == null) return false;
    return year < JobPostingX.now.year ||
        takesGraduates != null && year < currentClass;
  }

  /// Whether nothing in the posting turns away a student who graduates next.
  bool get mayTakeGraduates =>
      takesGraduates != false && takesNewcomers != false && !isPast;

  /// Whether nothing in the posting turns away a licensed nurse without
  /// experience.
  bool get mayTakeNewcomers =>
      takesNewcomers != false &&
      !(isPast && takesGraduates == true && !takesLicensed);

  /// Who can apply: `2027년 졸업 예정자`, `신입·경력`, `경력 3년 이상`.
  ListingLabel get label {
    if (isInDoubt) return ('경력 조건 확인 필요', ListingTone.unsure);
    final tone = isPast ? ListingTone.plain : ListingTone.open;
    if (takesGraduates ?? false) {
      return (classOf == null ? '졸업 예정자 가능' : '$classOf년 졸업 예정자', tone);
    }
    if (isRecruitment && classOf != null) return ('$classOf년 신규 채용', tone);
    if (career?.label case final label?) return (label, ListingTone.plain);
    return switch (takesNewcomers) {
      true => ('신규', ListingTone.plain),
      false => ('경력', ListingTone.plain),
      null => ('경력 조건 미등록', ListingTone.missing),
    };
  }

  static JobNewcomers _read(JobPosting job) {
    final title = JobText.clean(job.title);
    final requirements = JobBrief.requirementsOf(job);
    final career = requirements.career;

    int? classOf;
    var welcomes = false;
    var refuses = false;
    for (final text in [
      title,
      job.relJobsNm,
      job.certificate,
      job.jobCont,
      job.etcPfCond,
      job.etcHopeCont,
    ]) {
      for (final match in _graduating.allMatches(text)) {
        if (_isForOthers(text, match)) continue;
        if (_isRefused(text, match)) {
          refuses = true;
        } else {
          welcomes = true;
          classOf = _later(classOf, _yearBefore(text, match.start));
        }
      }
    }

    final newNurse =
        _newNurse.firstMatch(title) ?? _newNurse.firstMatch(job.relJobsNm);
    if (_newNurse.firstMatch(title) case final match?) {
      // The terms may be copied from last year's, and the title may name the
      // year it was put up in: "2026년 하반기 신규간호사" of the class of 2027.
      classOf = _later(classOf, _yearBefore(title, match.start, reach: 40));
    }

    final asksForCareer =
        _experienced.hasMatch(title) && !_notOnlyExperienced.hasMatch(title);
    final isInDoubt =
        requirements.careerOtherwise != null ||
        asksForCareer && (career?.takesNewcomers ?? false) ||
        welcomes && refuses ||
        welcomes && career != null && !career.takesNewcomers;
    return JobNewcomers(
      career: career,
      careerOtherwise: requirements.careerOtherwise,
      takesNewcomers: isInDoubt
          ? null
          : career?.takesNewcomers ??
                (newNurse != null || welcomes
                    ? true
                    : asksForCareer
                    ? false
                    : null),
      takesGraduates: welcomes == refuses ? null : welcomes,
      takesLicensed: _licensed.hasMatch(job.certificate),
      isRecruitment: newNurse != null,
      classOf: classOf,
      isInDoubt: isInDoubt,
    );
  }

  /// "졸업예정자", "졸업(예정)자", "면허 소지자 또는 취득 예정자", "국가시험
  /// 응시대상자", but not the "졸업(예정)증명서" to send in.
  static final _graduating = RegExp(
    r'졸업\s*\(?\s*예정(?!\s*\)?\s*(?:증명|확인|서))|'
    r'(?<=간호사\s*면허[^\n;]{0,16})취득\s*\(?\s*예정|'
    r'(?:국가\s*(?:시험|고시)|국시)\s*(?:응시|합격)\s*\(?\s*(?:대상|예정)',
  );

  static int? _later(int? one, int? other) =>
      one == null || other != null && other > one ? other : one;

  static bool _isRefused(String text, Match match) =>
      _refusal.hasMatch(text.substring(match.end)) ||
      _refusalAhead.hasMatch(text.substring(0, match.start));

  /// "(졸업예정자는 제외)", "졸업예정자(2027.2.)는 지원할 수 없음", but not
  /// "졸업예정자는 국시 불합격 시 입사 불가" or "졸업예정자 외 지원 불가"
  static final _refusal = RegExp(
    r'^(?:(?!가능|포함|환영|우대|한정|또는|및|합격|취득|면허|기\s*졸업|아닌|'
    r'외[\s는에]|로서|중\s|(?<!응)시\s|[;,\n]|(?<=[가-힣])\.\s).){0,24}?'
    r'(?:제외|불가|제한(?!\s*이?\s*없)|수\s*(?:는\s*)?없|안\s*[됨됩돼되]|'
    r'(?:받|채용하|모집하|선발하)지\s*않)',
  );

  /// "지원 제외 대상: 휴학생, 졸업예정자"
  static final _refusalAhead = RegExp(
    r'(?:제외|불가)\s*(?:대상)?\s*자?\s*[:：](?:(?!가능|환영|우대|자격)[^\n])*$',
  );

  /// Whether [match] is about another trade or degree the posting also hires:
  /// "보건학, 행정학 학사학위 소지자(졸업예정자 포함)".
  static bool _isForOthers(String text, Match match) {
    final start = match.start == 0
        ? 0
        : text.lastIndexOf('\n', match.start - 1) + 1;
    final end = text.indexOf('\n', match.end);
    final line = text.substring(start, end < 0 ? text.length : end);
    return _higherDegree.hasMatch(line) ||
        _otherField.hasMatch(line) && !_nursing.hasMatch(line);
  }

  static final _higherDegree = RegExp('석사|박사');
  static final _otherField = RegExp(
    r'(?:보건|행정|통계|경영|복지|병리|방사선|치료|영양|약|전산|컴퓨터|공)학|조무사',
  );
  static final _nursing = RegExp('간호(?!조무)');

  /// "신규간호사", "신규(공채) 간호사", "신규 및 경력직 간호사", "정규직(신입)
  /// 간호사", "졸업예정 간호사", but not "신규직원", "간호사 신규채용" or a
  /// "웨이팅 신규간호사" who waits for another hospital.
  static final _newNurse = RegExp(
    r'(?<!웨이팅\s*(?:중인\s*)?)'
    r'(?:신규|신입|신졸|졸업\s*\(?\s*예정\s*\)?\s*자?)\s*\)?\s*'
    r'(?:\(\s*공\s*(?:채|개\s*채용)\s*\)\s*|'
    r'(?:[,·/&+]|및|또는|와)?\s*\(?\s*경력(?:직|자)?\s*\)?\s*)?간호사|'
    r'간호사\s*\(\s*(?:신규|신입)',
  );

  static final _experienced = RegExp(r'경력(?:직|자|\s*간호사|\s*\d)|유경험자');
  static final _notOnlyExperienced = RegExp(r'신규|신입|신졸|무관|초보|우대|단절');

  static final _licensed = RegExp(r'면허증?\s*(?:소지|취득자|보유)|기\s*졸업');

  /// The last year [text] names in the [reach] letters before [end].
  static int? _yearBefore(String text, int end, {int reach = 24}) {
    int? year;
    for (final match in _year.allMatches(text)) {
      if (match.end > end) break;
      if (end - match.end > reach) continue;
      final named = match[1] == null
          ? 2000 + int.parse(match[2]!)
          : int.parse(match[1]!);
      if (named >= 2010 && named <= currentClass + 1) year = named;
    }
    return year;
  }

  /// "2027", "27년", but not the "15년" of "15년 이상" or "15년차".
  static final _year = RegExp(
    r'(?<![\d.])(20\d\d)(?!\d)|'
    r'(?<![\d.])(\d\d)(?=\s*년(?!\s*(?:이상|이하|미만|차|제|간)))',
  );
}
