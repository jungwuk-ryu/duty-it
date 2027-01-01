import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/models/notification_summary.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';

// 21:00 on Saturday, 5 December 2026, in Korea.
final _now = DateTime.utc(2026, 12, 5, 12);

AppNotification _alarm(
  String type, {
  Map<String, dynamic>? event,
  Map<String, dynamic>? job,
  Map<String, dynamic>? program,
  String? label,
  String? title,
  String? body,
  String createdAt = '2026-12-04T20:00:00',
}) => AppNotification.fromJson({
  'id': 1,
  'type': type,
  'isRead': false,
  'createdAt': createdAt,
  'subscriptionLabel': ?label,
  'title': ?title,
  'body': ?body,
  'target': {
    if (event != null) ...{'targetType': 'EVENT', 'event': event},
    if (job != null) ...{'targetType': 'JOB_POSTING', 'jobPosting': job},
    if (program != null) ...{
      'targetType': 'VOLUNTEER_PROGRAM',
      'volunteerProgram': program,
    },
  },
});

Map<String, dynamic> _program({
  String status = 'OPEN',
  String? recruitStartDate,
  String? recruitEndDate = '2026-12-06',
}) => {
  'id': 35,
  'title': '무료 진료소 간호 봉사',
  'organization': {'id': 3, 'name': '서울 무료진료소'},
  'category': 'NURSING',
  'status': status,
  'region': 'SEOUL',
  'sigungu': '종로구',
  'recruitStartDate': recruitStartDate,
  'recruitEndDate': recruitEndDate,
};

Map<String, dynamic> _event({
  String title = '2026 청춘런 의료부스 자원봉사자 모집',
  String host = '대한중앙의료봉사회',
  String? startAt,
  String? endAt,
  String? recruitmentStartAt,
  String? recruitmentEndAt,
}) => {
  'id': 1055,
  'title': title,
  'startAt': startAt,
  'endAt': endAt,
  'recruitmentStartAt': recruitmentStartAt,
  'recruitmentEndAt': recruitmentEndAt,
  'eventType': 'VOLUNTEER',
  'host': {'id': 7, 'name': host},
};

Map<String, dynamic> _job({String receiptCloseDt = '20261231'}) => {
  'id': 7611,
  'wantedTitle': '엔케이세종병원 병동 3교대 간호사 모집',
  'corpNm': '엔케이세종병원',
  'receiptCloseDt': receiptCloseDt,
};

NotificationSummary _summary(
  AppNotification alarm, {
  DateTime? now,
  List<NotificationSubscription> subscriptions = const [],
}) => NotificationSummary.of(
  alarm,
  subscriptions: subscriptions,
  now: now ?? _now,
);

List<String> _texts(NotificationSummary summary) => [
  for (final fact in summary.facts) fact.text,
];

void main() {
  setUp(() => JobPostingX.clock = () => _now);
  tearDown(() => JobPostingX.clock = DateTime.now);

  group('bookmark alarms read their dates against now', () {
    test('a deadline that has passed no longer says when it closes', () {
      final alarm = _alarm(
        'RECRUITMENT_END',
        event: _event(
          startAt: '2026-12-06T07:00:00',
          recruitmentEndAt: '2026-12-05T23:59:00',
        ),
      );

      final tonight = _summary(alarm);
      expect(tonight.headline, '모집 마감 · 북마크한 행사');
      expect(_texts(tonight), ['오늘 마감', '행사 12월 6일']);
      expect(tonight.facts.first.tone, CalendarTone.deadline);

      // Two days later, the alarm sent "the day before" is not about tomorrow.
      final later = _summary(alarm, now: DateTime.utc(2026, 12, 7, 3));
      expect(_texts(later), ['모집 마감됨']);
      expect(later.facts.single.past, isTrue);
    });

    test('a time that stands for the whole day is left out', () {
      final closesAtSix = _summary(
        _alarm(
          'RECRUITMENT_END',
          event: _event(recruitmentEndAt: '2026-12-06T18:00:00'),
        ),
      );
      expect(_texts(closesAtSix), ['내일 18:00 마감']);

      final startsOnMonday = _summary(
        _alarm('EVENT_START', event: _event(startAt: '2026-12-07T00:00:00')),
      );
      expect(_texts(startsOnMonday), ['12월 7일 (월) 시작']);
      // Only today and tomorrow are colored.
      expect(startsOnMonday.facts.single.tone, isNull);
    });

    test('a deadline that names only its day lasts through it', () {
      final thatDay = DateTime.utc(2026, 12, 6, 1);
      final nextDay = DateTime.utc(2026, 12, 6, 15);
      for (final (type, tonight, today, after) in [
        ('RECRUITMENT_END', '내일 마감', '오늘 마감', '모집 마감됨'),
        ('RECRUITMENT_START', '내일 마감', '오늘 마감', '모집 마감됨'),
        ('EVENT_SUBSCRIPTION_HOST', '내일 모집 마감', '오늘 모집 마감', '모집 마감됨'),
      ]) {
        final alarm = _alarm(
          type,
          event: _event(recruitmentEndAt: '2026-12-06T00:00:00'),
        );
        expect(_texts(_summary(alarm)), [tonight], reason: type);
        expect(_texts(_summary(alarm, now: thatDay)), [today], reason: type);
        expect(_texts(_summary(alarm, now: nextDay)), [after], reason: type);
      }
    });

    test('an event that has begun runs until its last day, then ends', () {
      final running = _summary(
        _alarm(
          'EVENT_START',
          event: _event(
            startAt: '2026-12-05T09:00:00',
            endAt: '2026-12-08T18:00:00',
          ),
        ),
      );
      expect(_texts(running), ['진행 중', '12월 8일까지']);
      expect(running.facts.first.tone, CalendarTone.event);

      final ended = _summary(
        _alarm('EVENT_START', event: _event(startAt: '2026-12-04T09:00:00')),
      );
      expect(_texts(ended), ['종료된 행사']);
      expect(ended.facts.single.past, isTrue);
    });

    test('applications that have opened show how long they stay open', () {
      final opensTomorrow = _summary(
        _alarm(
          'RECRUITMENT_START',
          event: _event(
            recruitmentStartAt: '2026-12-06T10:00:00',
            recruitmentEndAt: '2026-12-27T23:59:00',
          ),
        ),
      );
      expect(_texts(opensTomorrow), ['내일 10:00 시작', '12월 27일 마감']);
      expect(opensTomorrow.status?.tone, CalendarTone.opening);

      final open = _summary(
        _alarm(
          'RECRUITMENT_START',
          event: _event(
            recruitmentStartAt: '2026-12-01T10:00:00',
            recruitmentEndAt: '2026-12-27T23:59:00',
          ),
        ),
      );
      expect(_texts(open), ['모집 중', '12월 27일 (일) 마감']);
      expect(open.status?.text, '모집 중');

      // A close deadline says more than that applications are open.
      final closing = _summary(
        _alarm(
          'RECRUITMENT_START',
          event: _event(
            recruitmentStartAt: '2026-12-01T10:00:00',
            recruitmentEndAt: '2026-12-05T23:59:00',
          ),
        ),
      );
      expect(_texts(closing), ['오늘 마감']);
      expect(closing.status?.tone, CalendarTone.deadline);
    });
  });

  group('new posting alarms say which condition they met', () {
    test('a keyword alarm names the keyword its title contains', () {
      final alarm = _alarm(
        'EVENT_SUBSCRIPTION_KEYWORD',
        event: _event(title: 'ICU 신규 간호사 교육', startAt: '2026-12-12T15:00:00'),
      );
      const keywords = [
        NotificationSubscription(
          id: 1,
          type: NotificationSubscriptionType.jobKeyword,
          keyword: '신규',
        ),
        NotificationSubscription(
          id: 2,
          type: NotificationSubscriptionType.eventKeyword,
          keyword: 'icu',
        ),
      ];

      final summary = _summary(alarm, subscriptions: keywords);
      expect(summary.headline, '새 행사 · ‘icu’ 키워드');
      expect(_texts(summary), ['12월 12일 (토) 15:00 시작', '대한중앙의료봉사회']);

      // A keyword removed since is not guessed at.
      expect(_summary(alarm).headline, '새 행사 · 맞춤 키워드');
    });

    test('host, type and company alarms name what the user follows', () {
      final host = _summary(
        _alarm(
          'EVENT_SUBSCRIPTION_HOST',
          event: _event(host: '병원간호사회', startAt: '2026-12-07T08:30:00'),
        ),
      );
      expect(host.headline, '새 행사 · 병원간호사회');
      // The headline already names the host.
      expect(_texts(host), ['12월 7일 (월) 08:30 시작']);

      final type = _summary(
        _alarm(
          'EVENT_SUBSCRIPTION_TYPE',
          event: _event(recruitmentEndAt: '2026-12-06T23:59:00'),
        ),
      );
      expect(type.headline, '새 행사 · 봉사');
      expect(_texts(type), ['내일 모집 마감', '대한중앙의료봉사회']);

      final company = _summary(_alarm('JOB_SUBSCRIPTION_COMPANY', job: _job()));
      expect(company.headline, '새 채용공고 · 엔케이세종병원');
      expect(_texts(company), ['D-26']);
    });

    test('the condition the server names is the one shown', () {
      final keyword = _summary(
        _alarm('JOB_SUBSCRIPTION_KEYWORD', job: _job(), label: 'ICU 신규'),
      );
      // Even with the keyword deleted since.
      expect(keyword.headline, '새 채용공고 · ‘ICU 신규’ 키워드');

      final company = _summary(
        _alarm('JOB_SUBSCRIPTION_COMPANY', job: _job(), label: '(주)엔케이'),
      );
      expect(company.headline, '새 채용공고 · (주)엔케이');

      final host = _summary(
        _alarm('EVENT_SUBSCRIPTION_HOST', event: _event(), label: '병원간호사회'),
      );
      expect(host.headline, '새 행사 · 병원간호사회');

      final type = _summary(
        _alarm('EVENT_SUBSCRIPTION_TYPE', event: _event(), label: '봉사'),
      );
      expect(type.headline, '새 행사 · 봉사');
    });

    test('a blank or misplaced condition is not shown', () {
      final blank = _summary(
        _alarm('JOB_SUBSCRIPTION_COMPANY', job: _job(), label: '  '),
      );
      expect(blank.headline, '새 채용공고 · 엔케이세종병원');

      final bookmark = _summary(
        _alarm(
          'RECRUITMENT_END',
          event: _event(recruitmentEndAt: '2026-12-06T23:59:00'),
          label: '봉사',
        ),
      );
      expect(bookmark.headline, isNot(contains('봉사')));
    });

    test(
      'an older alarm finds its keyword in any field, as the server did',
      () {
        NotificationSubscription keyword(String keyword) =>
            NotificationSubscription(
              id: 1,
              type: NotificationSubscriptionType.jobKeyword,
              keyword: keyword,
            );
        String headline(String word) => _summary(
          _alarm('JOB_SUBSCRIPTION_KEYWORD', job: _job()),
          subscriptions: [keyword(word)],
        ).headline;

        // ‘세종’ is in the company's name and ‘3교대’ in the title.
        expect(headline('세종 3교대'), '새 채용공고 · ‘세종 3교대’ 키워드');
        expect(headline('3 교대'), '새 채용공고 · ‘3 교대’ 키워드');
        expect(headline('중환자실'), '새 채용공고 · 맞춤 키워드');
      },
    );

    test('a job deadline is said as today or tomorrow when that close', () {
      List<String> deadline(String date) => _texts(
        _summary(
          _alarm('JOB_SUBSCRIPTION_KEYWORD', job: _job(receiptCloseDt: date)),
        ),
      );

      expect(deadline('20261205'), ['엔케이세종병원', '오늘 마감']);
      expect(deadline('20261206'), ['엔케이세종병원', '내일 마감']);
      expect(deadline('20261231'), ['엔케이세종병원', 'D-26']);
      expect(deadline('20261201'), ['엔케이세종병원', '마감된 공고']);
    });
  });

  test('what matters now is tagged first, and the rest follows', () {
    final closesToday = _summary(
      _alarm('JOB_SUBSCRIPTION_KEYWORD', job: _job(receiptCloseDt: '20261205')),
    );
    expect(closesToday.status?.text, '오늘 마감');
    expect([for (final fact in closesToday.details) fact.text], ['엔케이세종병원']);

    // Most alarms have nothing that close.
    final later = _summary(_alarm('JOB_SUBSCRIPTION_KEYWORD', job: _job()));
    expect(later.status, isNull);
    expect([for (final fact in later.details) fact.text], ['엔케이세종병원', 'D-26']);
  });

  group('bookmarked postings', () {
    test('a deadline is read against now, not as it was sent', () {
      final closing = _summary(
        _alarm(
          'JOB_RECRUITMENT_END',
          job: _job(receiptCloseDt: '20261206'),
          title: '엔케이세종병원 채용 마감 3일 전',
          body: '병동 3교대 간호사 모집 · 12월 6일까지',
        ),
      );
      expect(closing.headline, '접수 마감 · 북마크한 채용공고');
      expect(closing.title, '엔케이세종병원 병동 3교대 간호사 모집');
      expect(_texts(closing), ['엔케이세종병원', '내일 마감']);

      final open = _summary(_alarm('JOB_RECRUITMENT_START', job: _job()));
      expect(open.headline, '접수 시작 · 북마크한 채용공고');
    });

    test('a change says from what to what', () {
      final moved = _summary(
        _alarm(
          'JOB_CHANGED',
          job: _job(),
          title: '채용 마감일이 바뀌었어요',
          body: '12월 20일 → 12월 31일',
        ),
      );
      expect(moved.headline, '공고 변경 · 북마크한 채용공고');
      expect(_texts(moved), ['마감일 12월 20일 → 12월 31일', '엔케이세종병원']);

      // One that is close now matters more than where it was.
      final sooner = _summary(
        _alarm(
          'JOB_CHANGED',
          job: _job(receiptCloseDt: '20261206'),
          title: '공고 내용이 바뀌었어요',
          body: '마감일 12월 20일 → 12월 6일 · 지원 자격',
        ),
      );
      expect(sooner.status?.text, '내일 마감');
      expect(sooner.details.first.text, '마감일 12월 20일 → 12월 6일 · 지원 자격');

      // The server names the posting here, as the row does already.
      final asksMore = _summary(
        _alarm(
          'JOB_CHANGED',
          job: _job(),
          title: '지원 자격이 바뀌었어요',
          body: '엔케이세종병원 병동 3교대 간호사 모집',
        ),
      );
      expect(_texts(asksMore), ['지원 자격이 바뀌었어요', '엔케이세종병원']);
    });

    test('an event tells of a deadline that moved', () {
      AppNotification moved(String end) => _alarm(
        'EVENT_CHANGED',
        event: _event(recruitmentEndAt: end),
        title: '모집 마감일이 바뀌었어요',
        body: '12월 5일 → 12월 20일',
      );
      final later = _summary(moved('2026-12-20T18:00:00'));
      expect(later.headline, '마감일 변경 · 북마크한 행사');
      expect(_texts(later), ['마감일 12월 5일 → 12월 20일']);

      final gone = _summary(
        moved('2026-12-20T18:00:00'),
        now: DateTime.utc(2026, 12, 21, 3),
      );
      expect(_texts(gone).last, '모집 마감됨');
    });
  });

  test('a kind the app does not know is told in the server’s words', () {
    final message = _summary(
      _alarm('SOMETHING_NEW', title: '서율이 친구 요청을 보냈어요', body: '확인해 주세요'),
    );
    expect(message.headline, '새 알림');
    expect(message.title, '서율이 친구 요청을 보냈어요');
    expect(_texts(message), ['확인해 주세요']);

    expect(_summary(_alarm('SOMETHING_NEW')).title, '새 알림이 있어요');
  });

  test('what friends did is told in the server’s words', () {
    for (final (type, headline) in [
      ('FRIEND_REQUEST', '친구 요청'),
      ('FRIEND_ADDED', '새 친구'),
      ('MEETUP_INVITED', '만나는 날'),
      ('MEETUP_CANCELLED', '만나는 날'),
      ('USER_REPORT_RESULT', '신고 결과'),
      ('WARD_JOIN_REQUEST', '병동 요청'),
      ('WARD_JOINED', '병동'),
      ('WARD_ROSTER', '병동 근무표'),
      ('WARD_OWNER', '병동'),
      ('JOB_DOCUMENT_RESULT', '서류 발표'),
      ('JOB_INTERVIEW', '면접'),
      ('JOB_FINAL_RESULT', '최종 발표'),
      ('JOB_APPLICATION_CHANGED', '전형 일정'),
      ('WAKE_HELP_REQUEST', '깨워 주기'),
      ('WAKE_NO_ANSWER', '깨워 주기'),
      ('WAKE_ANSWERED', '깨워 주기'),
      ('WAKE_HELP_ACCEPTED', '깨워 줄 사람'),
      ('WAKE_HELP_ENDED', '깨워 줄 사람'),
      ('WAKE_ALARM_UNCONFIRMED', '알람 점검'),
    ]) {
      final message = _summary(_alarm(type, title: '하은님이에요', body: '한 줄'));
      expect(message.headline, headline);
      expect(message.title, '하은님이에요');
      expect(message.isMessage, isTrue);
      expect(_texts(message), ['한 줄']);
    }
  });

  group('volunteer alarms', () {
    test('a bookmarked program closing tomorrow says so first', () {
      final closing = _summary(
        _alarm('VOLUNTEER_RECRUITMENT_END', program: _program()),
      );
      expect(closing.headline, '모집 마감 · 북마크한 봉사');
      expect(closing.title, '무료 진료소 간호 봉사');
      expect(closing.status?.text, '내일 마감');
      expect(closing.status?.tone, CalendarTone.deadline);
      expect([for (final fact in closing.details) fact.text], ['서울 무료진료소']);

      final reopened = _summary(
        _alarm(
          'VOLUNTEER_RECRUITMENT_START',
          program: _program(recruitEndDate: null),
        ),
      );
      expect(reopened.headline, '모집 재개 · 북마크한 봉사');
      expect(reopened.status?.text, '모집 중');

      final opened = _summary(
        _alarm(
          'VOLUNTEER_RECRUITMENT_START',
          program: _program(recruitEndDate: null),
          title: '서울 무료진료소 접수가 시작됐어요',
        ),
      );
      expect(opened.headline, '모집 시작 · 북마크한 봉사');
    });

    test('a new program names the condition it met', () {
      final keyword = _summary(
        _alarm(
          'VOLUNTEER_SUBSCRIPTION_KEYWORD',
          program: _program(recruitEndDate: '2026-12-20'),
          label: '간호',
        ),
      );
      expect(keyword.headline, '새 봉사 · ‘간호’ 키워드');
      expect(_texts(keyword), ['D-15', '서울 무료진료소']);

      // The organization is the reason, so its place follows instead.
      final organization = _summary(
        _alarm('VOLUNTEER_SUBSCRIPTION_ORGANIZATION', program: _program()),
      );
      expect(organization.headline, '새 봉사 · 서울 무료진료소');
      expect(_texts(organization), ['내일 마감', '서울 종로구']);

      final region = _summary(
        _alarm('VOLUNTEER_SUBSCRIPTION_REGION', program: _program()),
      );
      expect(region.headline, '새 봉사 · 서울 종로구');
      final labelled = _summary(
        _alarm(
          'VOLUNTEER_SUBSCRIPTION_REGION',
          program: _program(),
          label: '서울',
        ),
      );
      expect(labelled.headline, '새 봉사 · 서울');
    });

    test('a closed or upcoming program reads as it stands now', () {
      final closed = _summary(
        _alarm(
          'VOLUNTEER_RECRUITMENT_END',
          program: _program(status: 'CLOSED'),
        ),
      );
      expect(closed.status, isNull);
      expect(closed.facts.first.text, '모집 마감됨');
      expect(closed.facts.first.past, isTrue);

      final upcoming = _summary(
        _alarm(
          'VOLUNTEER_SUBSCRIPTION_KEYWORD',
          program: _program(status: 'UPCOMING', recruitStartDate: '2026-12-10'),
        ),
      );
      expect(upcoming.headline, '새 봉사 · 맞춤 키워드');
      expect(_texts(upcoming).first, '12월 10일 모집 시작');
    });

    test('without a label, the keyword its program matches is named', () {
      final alarm = _alarm(
        'VOLUNTEER_SUBSCRIPTION_KEYWORD',
        program: _program(),
      );
      const keywords = [
        NotificationSubscription(
          id: 1,
          type: NotificationSubscriptionType.eventKeyword,
          keyword: '진료소',
        ),
        NotificationSubscription(
          id: 2,
          type: NotificationSubscriptionType.volunteerKeyword,
          keyword: '무료진료소',
        ),
      ];
      expect(
        _summary(alarm, subscriptions: keywords).headline,
        '새 봉사 · ‘무료진료소’ 키워드',
      );
    });
  });

  test('an alarm of a newer kind still shows what it is about', () {
    final known = _summary(
      _alarm('EVENT_REMINDER', event: _event(startAt: '2026-12-09T09:00:00')),
    );
    expect(known.headline, '새 알림');
    expect(known.title, '2026 청춘런 의료부스 자원봉사자 모집');

    final bare = _summary(_alarm('EVENT_REMINDER'));
    expect(bare.title, '새 알림이 있어요');
    expect(_texts(bare), ['앱을 업데이트하면 자세히 볼 수 있어요']);
  });

  test('alarms are grouped by the day they came, timed to fit', () {
    DateTime sent(String at) => DateTime.parse(at);
    final cases = {
      '2026-12-05T14:32:00': (NotificationPeriod.today, '14:32'),
      '2026-12-05T00:10:00': (NotificationPeriod.today, '00:10'),
      '2026-12-04T20:00:00': (NotificationPeriod.yesterday, '20:00'),
      '2026-11-29T09:00:00': (NotificationPeriod.week, '11월 29일'),
      '2026-11-28T09:00:00': (NotificationPeriod.earlier, '11월 28일'),
      '2025-12-03T09:00:00': (NotificationPeriod.earlier, '2025년 12월 3일'),
    };
    for (final MapEntry(key: at, value: (period, time)) in cases.entries) {
      expect(NotificationPeriod.of(sent(at), _now), period, reason: at);
      expect(
        NotificationSummary.sentTimeText(sent(at), _now),
        time,
        reason: at,
      );
    }
    expect(NotificationPeriod.of(null, _now), NotificationPeriod.earlier);
    expect(NotificationSummary.sentTimeText(null, _now), '');
  });
}
