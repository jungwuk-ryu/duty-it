import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/models/subscription_keyword.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';

/// Why an alarm was sent: a date of something bookmarked, a change to it, or
/// a new posting that matched one of the user's conditions.
enum NotificationKind {
  eventStart('행사 시작'),
  recruitmentStart('모집 시작'),
  recruitmentEnd('모집 마감'),
  eventChanged('마감일 변경'),
  eventKeyword('새 행사'),
  eventHost('새 행사'),
  eventType('새 행사'),
  jobKeyword('새 채용공고'),
  jobCompany('새 채용공고'),
  jobRecruitmentStart('접수 시작'),
  jobRecruitmentEnd('접수 마감'),
  jobChanged('공고 변경'),
  volunteerOrganization('새 봉사'),
  volunteerKeyword('새 봉사'),
  volunteerRegion('새 봉사'),
  volunteerRecruitmentEnd('모집 마감'),
  volunteerRecruitmentStart('모집 시작'),
  volunteerRecruitmentReopened('모집 재개'),
  friendRequest('친구 요청'),
  friendAdded('새 친구'),
  meetup('만나는 날'),
  reportResult('신고 결과'),
  ward('병동'),
  wardRequest('병동 요청'),
  wardRoster('병동 근무표'),
  documentResult('서류 발표'),
  interview('면접'),
  finalResult('최종 발표'),
  applicationChanged('전형 일정'),
  wakeOthers('깨워 주기'),
  wakeHelper('깨워 줄 사람'),
  wakeAlarm('알람 점검'),
  unknown('새 알림');

  const NotificationKind(this.label);

  final String label;

  /// Whether the server tells what happened: it is about people, or about what
  /// follows from an application, rather than a posting to read it from.
  bool get isMessage => switch (this) {
    friendRequest ||
    friendAdded ||
    meetup ||
    reportResult ||
    ward ||
    wardRequest ||
    wardRoster ||
    documentResult ||
    interview ||
    finalResult ||
    applicationChanged ||
    wakeOthers ||
    wakeHelper ||
    wakeAlarm ||
    unknown => true,
    _ => false,
  };

  static NotificationKind of(AppNotification alarm) => switch (alarm.type) {
    'EVENT_START' => eventStart,
    'RECRUITMENT_START' => recruitmentStart,
    'RECRUITMENT_END' => recruitmentEnd,
    'EVENT_CHANGED' => eventChanged,
    'EVENT_SUBSCRIPTION_KEYWORD' => eventKeyword,
    'EVENT_SUBSCRIPTION_HOST' => eventHost,
    'EVENT_SUBSCRIPTION_TYPE' => eventType,
    'JOB_SUBSCRIPTION_KEYWORD' => jobKeyword,
    'JOB_SUBSCRIPTION_COMPANY' => jobCompany,
    'JOB_RECRUITMENT_START' => jobRecruitmentStart,
    'JOB_RECRUITMENT_END' => jobRecruitmentEnd,
    'JOB_CHANGED' => jobChanged,
    'VOLUNTEER_SUBSCRIPTION_ORGANIZATION' => volunteerOrganization,
    'VOLUNTEER_SUBSCRIPTION_KEYWORD' => volunteerKeyword,
    'VOLUNTEER_SUBSCRIPTION_REGION' => volunteerRegion,
    'VOLUNTEER_RECRUITMENT_END' => volunteerRecruitmentEnd,
    // Only one that opens for the first time comes with words of its own.
    'VOLUNTEER_RECRUITMENT_START' when alarm.title == null =>
      volunteerRecruitmentReopened,
    'VOLUNTEER_RECRUITMENT_START' => volunteerRecruitmentStart,
    'FRIEND_REQUEST' => friendRequest,
    'FRIEND_ADDED' => friendAdded,
    'MEETUP_INVITED' ||
    'MEETUP_SETTLED' ||
    'MEETUP_CANCELLED' ||
    'MEETUP_ANSWERED' => meetup,
    'USER_REPORT_RESULT' => reportResult,
    'WARD_JOINED' || 'WARD_OWNER' => ward,
    'WARD_JOIN_REQUEST' => wardRequest,
    'WARD_ROSTER' => wardRoster,
    'JOB_DOCUMENT_RESULT' => documentResult,
    'JOB_INTERVIEW' => interview,
    'JOB_FINAL_RESULT' => finalResult,
    'JOB_APPLICATION_CHANGED' => applicationChanged,
    'WAKE_HELP_REQUEST' || 'WAKE_NO_ANSWER' || 'WAKE_ANSWERED' => wakeOthers,
    'WAKE_HELP_ACCEPTED' || 'WAKE_HELP_ENDED' => wakeHelper,
    'WAKE_ALARM_UNCONFIRMED' => wakeAlarm,
    _ => unknown,
  };
}

/// The day group an alarm is listed under, by when it was sent.
enum NotificationPeriod {
  today('오늘'),
  yesterday('어제'),
  week('최근 7일'),
  earlier('이전');

  const NotificationPeriod(this.label);

  final String label;

  /// Sent times are Korean wall time, like the rest of the API.
  static NotificationPeriod of(DateTime? sentAt, DateTime now) {
    if (sentAt == null) return earlier;
    final daysAgo = -kstDaysUntil(sentAt, now: now);
    if (daysAgo <= 0) return today;
    if (daysAgo == 1) return yesterday;
    if (daysAgo < 7) return week;
    return earlier;
  }
}

/// One fact under an alarm's title. A [tone] marks a date that is close or a
/// state under way; a [past] fact has gone by.
typedef NotificationFact = ({String text, CalendarTone? tone, bool past});

NotificationFact _fact(String text, {CalendarTone? tone, bool past = false}) =>
    (text: text, tone: tone, past: past);

/// What a row says about an alarm. Dates are read against the time the list
/// is shown, not the time the alarm was sent, so an alarm about tomorrow
/// does not still say tomorrow a week later.
class NotificationSummary {
  const NotificationSummary._({
    required this.kind,
    required this.reason,
    required this.title,
    required this.facts,
    required this.time,
    this.isMessage = false,
  });

  /// The time the list reads its dates against. Tests set it.
  static DateTime Function() clock = DateTime.now;

  factory NotificationSummary.of(
    AppNotification notification, {
    List<NotificationSubscription> subscriptions = const [],
    DateTime? now,
  }) {
    now ??= clock();
    final kind = NotificationKind.of(notification);
    final time = sentTimeText(notification.createdAt, now);
    if (notification.title case final title? when kind.isMessage) {
      final body = notification.body?.trim() ?? '';
      return NotificationSummary._(
        kind: kind,
        reason: '',
        title: title,
        facts: [if (body.isNotEmpty) _fact(body)],
        time: time,
        isMessage: true,
      );
    }
    final event = notification.event;
    final job = notification.jobPosting;
    final program = notification.volunteerProgram;
    return NotificationSummary._(
      kind: kind,
      reason:
          _labelled(kind, notification.subscriptionLabel) ??
          _reasonOf(kind, event, job, program, subscriptions),
      title: event?.title ?? job?.title ?? program?.title ?? '새 알림이 있어요',
      facts: program != null && event == null && job == null
          ? _programFacts(kind, program, now)
          : _factsOf(kind, event, job, _changeOf(notification), now),
      time: time,
    );
  }

  final NotificationKind kind;

  /// Why the user got it: their bookmark, or the condition the posting met.
  final String reason;

  final String title;
  final List<NotificationFact> facts;

  /// When it was sent, as briefly as its day group allows.
  final String time;

  /// Whether it is told in the server's words, a sentence rather than facts.
  final bool isMessage;

  /// The line above the title: what happened, and why the user got it.
  String get headline =>
      reason.isEmpty ? kind.label : '${kind.label} · $reason';

  /// What matters about it now, shown first as a tag in the calendar's
  /// colors: a date of today or tomorrow, or a state under way. Most alarms
  /// have none, so the few that do stand out.
  NotificationFact? get status {
    final index = _statusIndex;
    return index < 0 ? null : facts[index];
  }

  /// The other facts, in plain text after the tag.
  List<NotificationFact> get details {
    final index = _statusIndex;
    return [
      for (final (i, fact) in facts.indexed)
        if (i != index) fact,
    ];
  }

  int get _statusIndex => facts.indexWhere((fact) => fact.tone != null);

  /// The time of day for alarms of today and yesterday, whose group names the
  /// day, and the date for older ones.
  static String sentTimeText(DateTime? sentAt, DateTime now) {
    if (sentAt == null) return '';
    final at = sentAt.seoulWallTime;
    return switch (NotificationPeriod.of(sentAt, now)) {
      NotificationPeriod.today ||
      NotificationPeriod.yesterday => _clockText(at),
      _ when at.year == now.toUtc().seoulWallTime.year =>
        '${at.month}월 ${at.day}일',
      _ => '${at.year}년 ${at.month}월 ${at.day}일',
    };
  }

  /// The condition the server says the alarm matched. Alarms from before it
  /// said so are worked out from the user's conditions instead.
  static String? _labelled(NotificationKind kind, String? label) {
    final named = _named(label);
    if (named == null) return null;
    return switch (kind) {
      NotificationKind.eventKeyword ||
      NotificationKind.jobKeyword ||
      NotificationKind.volunteerKeyword => '‘$named’ 키워드',
      NotificationKind.eventHost ||
      NotificationKind.eventType ||
      NotificationKind.jobCompany ||
      NotificationKind.volunteerOrganization ||
      NotificationKind.volunteerRegion => named,
      _ => null,
    };
  }

  static String _reasonOf(
    NotificationKind kind,
    Event? event,
    JobPosting? job,
    VolunteerProgram? program,
    List<NotificationSubscription> subscriptions,
  ) => switch (kind) {
    NotificationKind.eventStart ||
    NotificationKind.recruitmentStart ||
    NotificationKind.recruitmentEnd ||
    NotificationKind.eventChanged => '북마크한 행사',
    NotificationKind.eventKeyword =>
      _keyword(subscriptions, NotificationSubscriptionType.eventKeyword, [
            event?.title,
            event?.host.name,
          ]) ??
          '맞춤 키워드',
    NotificationKind.eventHost => _named(event?.host.name) ?? '구독한 주최',
    NotificationKind.eventType => event?.typeName ?? '구독한 행사 유형',
    NotificationKind.jobKeyword =>
      _keyword(subscriptions, NotificationSubscriptionType.jobKeyword, [
            job?.title,
            job?.companyName,
            job?.jobCategory,
            job?.location,
            ...?job?.keywordList,
          ]) ??
          '맞춤 키워드',
    NotificationKind.jobCompany => _named(job?.companyName) ?? '구독한 곳',
    NotificationKind.jobRecruitmentStart ||
    NotificationKind.jobRecruitmentEnd ||
    NotificationKind.jobChanged => '북마크한 채용공고',
    NotificationKind.volunteerRecruitmentEnd ||
    NotificationKind.volunteerRecruitmentStart ||
    NotificationKind.volunteerRecruitmentReopened => '북마크한 봉사',
    NotificationKind.volunteerOrganization =>
      _named(program?.organization.name) ?? '구독한 기관',
    // The server matches the title, the organization and the place.
    NotificationKind.volunteerKeyword =>
      _keyword(subscriptions, NotificationSubscriptionType.volunteerKeyword, [
            program?.title,
            program?.organization.name,
            program?.place,
          ]) ??
          '맞춤 키워드',
    NotificationKind.volunteerRegion =>
      (program == null ? null : VolunteerText.location(program)) ?? '구독한 지역',
    NotificationKind.friendRequest ||
    NotificationKind.friendAdded ||
    NotificationKind.meetup ||
    NotificationKind.reportResult ||
    NotificationKind.ward ||
    NotificationKind.wardRequest ||
    NotificationKind.wardRoster ||
    NotificationKind.documentResult ||
    NotificationKind.interview ||
    NotificationKind.finalResult ||
    NotificationKind.applicationChanged ||
    NotificationKind.wakeOthers ||
    NotificationKind.wakeHelper ||
    NotificationKind.wakeAlarm ||
    NotificationKind.unknown => '',
  };

  /// The user's keyword that the alarm's fields match, as the server matches
  /// them (see [SubscriptionKeyword]).
  static String? _keyword(
    List<NotificationSubscription> subscriptions,
    NotificationSubscriptionType type,
    List<String?> fields,
  ) {
    if (fields.every((field) => field == null)) return null;
    for (final subscription in subscriptions) {
      final keyword = subscription.keyword?.trim() ?? '';
      if (subscription.type == type &&
          SubscriptionKeyword.matches(keyword, fields)) {
        return '‘$keyword’ 키워드';
      }
    }
    return null;
  }

  static String? _named(String? name) {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty || trimmed == '?' ? null : trimmed;
  }

  /// What changed, as the server says it: from one deadline to another, or in
  /// a sentence.
  static String? _changeOf(AppNotification alarm) {
    final body = alarm.body ?? '';
    if (!body.contains('→')) return alarm.title;
    return body.startsWith('마감일') ? body : '마감일 $body';
  }

  static List<NotificationFact> _factsOf(
    NotificationKind kind,
    Event? event,
    JobPosting? job,
    String? change,
    DateTime now,
  ) {
    if (event != null) {
      final host = _named(event.host.name);
      return switch (kind) {
        NotificationKind.eventChanged => [
          if (change != null) _fact(change),
          ..._closing(event, now).where(_isPressing),
        ],
        NotificationKind.recruitmentEnd => _closing(event, now),
        NotificationKind.recruitmentStart => _opening(event, now),
        NotificationKind.eventStart => _starting(event, now),
        // The host already names the reason.
        NotificationKind.eventHost => _schedule(event, now),
        _ => [..._schedule(event, now), if (host != null) _fact(host)],
      };
    }
    if (job != null) {
      final where = kind == NotificationKind.jobCompany
          // The company already names the reason.
          ? (job.locationText.isEmpty
                ? null
                : JobListSummary.location(job.locationText))
          : _named(job.companyName);
      if (kind == NotificationKind.jobChanged) {
        return [
          if (change != null) _fact(change),
          ...[_deadline(job)].where(_isPressing),
          if (where != null) _fact(where),
        ];
      }
      return [if (where != null) _fact(where), _deadline(job)];
    }
    return [_fact('앱을 업데이트하면 자세히 볼 수 있어요')];
  }

  /// Whether a date says more than the change to it does.
  static bool _isPressing(NotificationFact fact) =>
      fact.tone != null || fact.past;

  /// Where a program's applications stand, then who runs it, or where it is
  /// when the organization is the reason.
  static List<NotificationFact> _programFacts(
    NotificationKind kind,
    VolunteerProgram program,
    DateTime now,
  ) {
    final where = kind == NotificationKind.volunteerOrganization
        // The organization already names the reason.
        ? VolunteerText.location(program)
        : _named(program.organization.name);
    return [?_programStatus(program, now), if (where != null) _fact(where)];
  }

  /// As the volunteer cards say it, today and tomorrow in words and in the
  /// calendar's colors.
  static NotificationFact? _programStatus(
    VolunteerProgram program,
    DateTime now,
  ) {
    final status = VolunteerText.status(program, now: now);
    if (status.isEmpty) return null;
    if (status == '마감') return _fact('모집 마감됨', past: true);
    if (status == '오늘 마감') {
      return _fact(status, tone: CalendarTone.deadline);
    }
    if (status == 'D-1') return _fact('내일 마감', tone: CalendarTone.deadline);
    if (status == '모집 중') return _fact(status, tone: CalendarTone.opening);
    return _fact(status);
  }

  /// A bookmarked event's deadline, then its day, if that is still ahead.
  static List<NotificationFact> _closing(Event event, DateTime now) {
    final end = event.recruitmentEndAt;
    if (end == null) return _schedule(event, now);
    final start = event.startAt;
    final eventDay = [
      if (start != null && now.isBefore(start) && !_sameDay(start, end))
        _fact('행사 ${_shortDate(start)}'),
    ];
    if (!hasDeadlinePassed(end, now: now)) {
      return [_until(end, now, '마감', CalendarTone.deadline), ...eventDay];
    }
    return [_fact('모집 마감됨', past: true), ...eventDay];
  }

  /// When applications open, or how long they stay open once they have.
  static List<NotificationFact> _opening(Event event, DateTime now) {
    final open = event.recruitmentStartAt;
    final end = event.recruitmentEndAt;
    if (open == null && end == null) return _schedule(event, now);
    if (open != null && now.isBefore(open)) {
      return [
        _until(open, now, '시작', CalendarTone.opening),
        if (end != null) _fact('${_shortDate(end)} 마감'),
      ];
    }
    if (end == null || !hasDeadlinePassed(end, now: now)) {
      final closing = end == null
          ? null
          : _until(end, now, '마감', CalendarTone.deadline);
      return [
        // A deadline that is close says more than that applications are open.
        if (closing?.tone == null) _fact('모집 중', tone: CalendarTone.opening),
        ?closing,
      ];
    }
    return [_fact('모집 마감됨', past: true)];
  }

  /// When a bookmarked event starts, or how it stands once it has.
  static List<NotificationFact> _starting(Event event, DateTime now) {
    final start = event.startAt;
    if (start == null) return _schedule(event, now);
    if (now.isBefore(start)) {
      return [_until(start, now, '시작', CalendarTone.event)];
    }
    return _afterStart(event, now);
  }

  /// The next date of a new event: when applications close, else when it
  /// starts.
  static List<NotificationFact> _schedule(Event event, DateTime now) {
    final end = event.recruitmentEndAt;
    if (end != null && !hasDeadlinePassed(end, now: now)) {
      return [_until(end, now, '모집 마감', CalendarTone.deadline)];
    }
    final start = event.startAt;
    if (start == null) {
      return [if (end != null) _fact('모집 마감됨', past: true)];
    }
    if (now.isBefore(start)) return [_fact('${_when(start, now)} 시작')];
    return _afterStart(event, now);
  }

  static List<NotificationFact> _afterStart(Event event, DateTime now) {
    final finishes = event.finishesAt;
    if (finishes != null && kstDaysUntil(finishes, now: now) < 0) {
      return [_fact('종료된 행사', past: true)];
    }
    final end = event.endAt;
    return [
      _fact('진행 중', tone: CalendarTone.event),
      if (end != null && kstDaysUntil(end, now: now) > 0)
        _fact('${_shortDate(end)}까지'),
    ];
  }

  /// A date ahead, in the tone of its kind when it is today or tomorrow.
  static NotificationFact _until(
    DateTime at,
    DateTime now,
    String what,
    CalendarTone tone,
  ) => _fact(
    '${_when(at, now)} $what',
    tone: kstDaysUntil(at, now: now) <= 1 ? tone : null,
  );

  /// A posting's deadline in the job list's D-day, said as today or tomorrow
  /// and colored when it is that close.
  static NotificationFact _deadline(JobPosting job) {
    if (job.isClosed) return _fact('마감된 공고', past: true);
    final label = job.closeLabel;
    if (label == 'D-Day') return _fact('오늘 마감', tone: CalendarTone.deadline);
    final days = RegExp(r'^D\s*-\s*(\d+)$').firstMatch(label)?.group(1);
    if (days == null) return _fact(label);
    final count = int.parse(days);
    return count == 1
        ? _fact('내일 마감', tone: CalendarTone.deadline)
        : _fact('D-$count');
  }

  /// A date ahead, named as today or tomorrow when it is. Its time is left
  /// out when it stands for the whole day.
  static String _when(DateTime at, DateTime now) {
    final wall = at.seoulWallTime;
    final day = switch (kstDaysUntil(at, now: now)) {
      0 => '오늘',
      1 => '내일',
      _ =>
        '${wall.month}월 ${wall.day}일 (${AppUtils.weekDay2Text(wall.weekday)})',
    };
    return isDateOnly(wall) ? day : '$day ${_clockText(wall)}';
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      AppUtils.isSameDay(a.seoulWallTime, b.seoulWallTime);

  static String _shortDate(DateTime at) {
    final wall = at.seoulWallTime;
    return '${wall.month}월 ${wall.day}일';
  }

  static String _clockText(DateTime wall) =>
      '${wall.hour.toString().padLeft(2, '0')}:'
      '${wall.minute.toString().padLeft(2, '0')}';
}
