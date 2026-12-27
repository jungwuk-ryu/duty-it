import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api(this.body) : super(currentFirebaseUser: () => null);

  final String body;
  final requests = <(String, Map<String, dynamic>?)>[];

  @override
  Future<Response<T>> get<T>(
    String url, {
    Map<String, String>? headers,
    String? contentType,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
  }) async {
    requests.add((url, query));
    return Response<T>(statusCode: 200, bodyString: body);
  }

  @override
  Future<Response<T>> post<T>(
    String? url,
    dynamic body, {
    String? contentType,
    Map<String, String>? headers,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
    Progress? uploadProgress,
  }) async {
    requests.add((url!, query));
    return Response<T>(statusCode: 200, bodyString: this.body);
  }
}

const _card =
    '{"id":183,"title":" 서울빛초롱축제 의료부스 자원봉사자 모집 ",'
    '"organization":{"id":39,"name":"대한중앙의료봉사회"},'
    '"category":"NURSING","status":"OPEN","region":"SEOUL",'
    '"sigungu":"종로구","place":"  ","recruitStartDate":null,'
    '"recruitEndDate":"2026-12-20","activityStartDate":"2026-12-11",'
    '"activityEndDate":"2026-12-20","weekdays":["MONDAY","HOLIDAY"],'
    '"timeSlots":["EVENING"],"recruitCount":10,"appliedCount":3,'
    '"openSessionCount":2,"tags":["NURSE_PREFERRED","ONLINE","SOMETHING_NEW"],'
    '"eligibleFor":["ALL","NURSE"],"sources":["DUIT","V1365"],'
    '"summary":null,"thumbnail":"https://example.com/poster.webp",'
    '"eventId":1081,"latitude":null,"longitude":null,'
    '"locationPrecision":null,"distanceMeters":null,'
    '"lastPostedAt":"2026-12-11T13:33:05.914416","isBookmarked":true}';

void main() {
  test('only the requested item can confirm a bookmark or detail', () async {
    final api = _Api('{"id":2,"programId":2,"eventId":2,"isBookmarked":true}');
    expect(await api.toggleVolunteerBookmark(1), isA<RequestFail>());
    expect(await api.toggleBookmark(1), isA<RequestFail>());
    expect(await api.getEventDetail(1), isA<RequestFail>());
    expect(await api.getJobPostingDetail(1), isA<RequestFail>());
    expect(await api.getCompanyDetail(1), isA<RequestFail>());
  });

  test('the feed sends only the conditions picked', () async {
    final api = _Api(
      '{"content":[],"pageInfo":{"hasNext":false,"nextCursor":null,"pageSize":0}}',
    );

    await api.getVolunteers();
    await api.getVolunteers(
      cursor: 'abc',
      size: 10,
      sort: VolunteerSortingType.latest,
      categories: [VolunteerCategory.nursing, VolunteerCategory.care],
      eligibility: VolunteerEligibility.nursingStudent,
      regions: [WorkRegion.seoul, WorkRegion.gyeonggi],
      dates: [DateTime.utc(2026, 12, 31), DateTime.utc(2027, 1, 2)],
      weekdays: [Weekday.saturday, Weekday.sunday],
      timeSlots: [VolunteerTimeSlot.morning],
      online: false,
      includeUpcoming: false,
      keyword: '  헌혈  ',
      organizationId: 7,
    );

    final first = Uri.parse(api.requests[0].$1);
    expect(first.path, '/v1/volunteers');
    expect(first.queryParametersAll, {
      'size': ['20'],
      'sort': ['DEADLINE'],
    });

    final second = Uri.parse(api.requests[1].$1);
    expect(second.queryParametersAll, {
      'size': ['10'],
      'sort': ['LATEST'],
      'cursor': ['abc'],
      'categories': ['NURSING', 'CARE'],
      'eligibility': ['NURSING_STUDENT'],
      'regions': ['SEOUL', 'GYEONGGI'],
      'dates': ['2026-12-31', '2027-01-02'],
      'weekdays': ['SATURDAY', 'SUNDAY'],
      'timeSlots': ['MORNING'],
      'online': ['false'],
      'includeUpcoming': ['false'],
      'keyword': ['헌혈'],
      'organizationId': ['7'],
    });
  });

  test('a search the server would refuse is left out or cut to fit', () {
    expect(ApiClient.volunteerSearchKeyword(null), isNull);
    expect(ApiClient.volunteerSearchKeyword(' 간 '), isNull);
    expect(ApiClient.volunteerSearchKeyword('간호'), '간호');
    expect(ApiClient.volunteerSearchKeyword('가' * 60), '가' * 50);
    // An emoji across the 50th character is dropped whole.
    expect(ApiClient.volunteerSearchKeyword('${'가' * 49}😀'), '가' * 49);
    expect(ApiClient.volunteerSearchKeyword('가${' ' * 60}나'), isNull);
  });

  test('a card reads every field and skips values it does not know', () async {
    final api = _Api(
      '{"content":[$_card],"pageInfo":{"hasNext":true,'
      '"nextCursor":"next","pageSize":1}}',
    );

    final result = await api.getVolunteers();

    final page = (result as RequestSuccess<VolunteerProgramPage>).data;
    expect(page.pageInfo.hasNext, isTrue);
    expect(page.pageInfo.nextCursor, 'next');
    final card = page.programs.single;
    expect(card.id, 183);
    expect(card.title, '서울빛초롱축제 의료부스 자원봉사자 모집');
    expect(card.organization.name, '대한중앙의료봉사회');
    expect(card.category, VolunteerCategory.nursing);
    expect(card.status, VolunteerStatus.open);
    expect(card.region, WorkRegion.seoul);
    expect(card.sigungu, '종로구');
    expect(card.place, isNull);
    expect(card.recruitEndDate, DateTime.utc(2026, 12, 20));
    expect(card.activityStartDate, DateTime.utc(2026, 12, 11));
    expect(card.weekdays, [Weekday.monday]);
    expect(card.timeSlots, [VolunteerTimeSlot.evening]);
    expect(card.recruitCount, 10);
    expect(card.appliedCount, 3);
    expect(card.openSessionCount, 2);
    expect(card.tags, [VolunteerTag.nursePreferred, VolunteerTag.online]);
    expect(card.isOnline, isTrue);
    expect(card.eligibleFor, [
      VolunteerEligibility.all,
      VolunteerEligibility.nurse,
    ]);
    expect(card.sources, [VolunteerSource.duit, VolunteerSource.v1365]);
    expect(card.eventId, 1081);
    expect(card.isBookmarked, isTrue);
    expect(card.copyWith(isBookmarked: false).isBookmarked, isFalse);
  });

  test('a place leaves out the map button its posting has beside it', () {
    expect(volunteerPlace('해솔요양원 지도보기'), '해솔요양원');
    expect(volunteerPlace('본관 3층 지도 보기 '), '본관 3층');
    expect(volunteerPlace('지도보기'), isNull);
    expect(volunteerPlace('수요처 지도'), isNull);
    expect(volunteerPlace('지도보기 체험관'), '지도보기 체험관');
    expect(volunteerPlace(null), isNull);
  });

  test('a detail reads its sessions, AI summary and DU-IT event', () async {
    final api = _Api(
      '{"summary":$_card,"address":"서울 종로구 대학로 101","phone":null,'
      '"content":"모집 안내","contentTruncated":true,"requirements":"",'
      '"targetGroup":"환자","preTraining":null,"minAge":19,"maxAge":null,'
      '"gender":"무관","ai":{"summary":"한 줄","details":"- 혈압 측정",'
      '"eligibilityEvidence":null},'
      '"sessions":[{"source":"V1365","sourceId":3516760,"title":"1회차",'
      '"status":"OPEN","recruitStartDate":"2026-12-01",'
      '"recruitEndDate":"2026-12-20","activityStartDate":"2027-01-06",'
      '"activityEndDate":"2027-01-06","activityStartTime":"9:00:00",'
      '"activityEndTime":"13:30:00","weekdays":["WEDNESDAY"],'
      '"scheduleText":"매주 수요일","place":"본관","recruitCount":5,'
      '"appliedCount":1,"applyUrl":"https://www.1365.go.kr/vols/1"},'
      '{"source":"VMS","sourceId":"9","title":"지난 회차","status":"CLOSED",'
      '"applyUrl":"https://vms.or.kr/2"}],'
      '"event":{"id":1081,"title":"행사","startAt":"2027-01-19T09:30:00",'
      '"endAt":"2027-01-19T16:00:00","recruitmentStartAt":null,'
      '"recruitmentEndAt":"2026-12-20T23:59:00","uri":"https://example.com",'
      '"thumbnail":null,"eventType":"VOLUNTEER","host":{"id":144,'
      '"name":"열린의사회","thumbnail":null},"viewCount":29,'
      '"isBookmarked":false}}',
    );

    final result = await api.getVolunteerDetail(183);

    expect(api.requests.single.$1, '/v1/volunteers/183');
    final detail = (result as RequestSuccess<VolunteerProgramDetail>).data;
    expect(detail.program.id, 183);
    expect(detail.address, '서울 종로구 대학로 101');
    expect(detail.contentTruncated, isTrue);
    expect(detail.requirements, isNull);
    expect(detail.minAge, 19);
    expect(detail.ai?.details, '- 혈압 측정');
    final session = detail.sessions.first;
    expect(session.source, VolunteerSource.v1365);
    expect(session.sourceId, '3516760');
    expect(session.activityStartTime, '09:00');
    expect(session.activityEndTime, '13:30');
    expect(session.weekdays, [Weekday.wednesday]);
    expect(detail.openSessions.map((s) => s.title), ['1회차']);
    expect(detail.event?.id, 1081);
    expect(detail.event?.host.name, '열린의사회');
  });

  test('an organization lists its programs and the alert for it', () async {
    final api = _Api(
      '{"organization":{"id":39,"name":"대한중앙의료봉사회","region":null,'
      '"sigungu":null,"openProgramCount":1,"programCount":4},'
      '"subscriptionId":12,"programs":[$_card]}',
    );

    final result = await api.getVolunteerOrganization(39);

    expect(api.requests.single.$1, '/v1/volunteers/organizations/39');
    final detail = (result as RequestSuccess<VolunteerOrganizationDetail>).data;
    expect(detail.organization.programCount, 4);
    expect(detail.subscriptionId, 12);
    expect(detail.programs.single.id, 183);
  });

  test('organizations are searched by a trimmed keyword', () async {
    final api = _Api(
      '[{"id":5,"name":"서울대학교병원","region":"SEOUL","sigungu":"종로구",'
      '"openProgramCount":2,"programCount":11}]',
    );

    final found = await api.searchVolunteerOrganizations(keyword: ' 병원 ');
    await api.searchVolunteerOrganizations(keyword: ' ');

    final list = (found as RequestSuccess<List<VolunteerOrganization>>).data;
    expect(list.single.region, WorkRegion.seoul);
    expect(api.requests.map((request) => request.$2), [
      {'keyword': '병원', 'size': '20'},
      {'size': '20'},
    ]);
  });

  test(
    'a bookmark is toggled and bookmarks are read a page at a time',
    () async {
      final toggle = _Api('{"programId":183,"isBookmarked":true}');
      final saved = await toggle.toggleVolunteerBookmark(183);
      expect((saved as RequestSuccess<bool>).data, isTrue);
      expect(toggle.requests.single.$1, '/v1/volunteer-bookmarks/183');

      final list = _Api(
        '{"content":[$_card],"pageInfo":{"hasNext":false,"nextCursor":null,'
        '"pageSize":1}}',
      );
      await list.getVolunteerBookmarks(cursor: 'c');
      final (path, query) = list.requests.single;
      expect(path, '/v1/volunteer-bookmarks');
      expect(query, {'cursor': 'c', 'size': '50'});
    },
  );

  test(
    'alert conditions include volunteering and skip kinds unknown yet',
    () async {
      final api = _Api(
        '[{"id":1,"type":"VOLUNTEER_REGION","region":"BUSAN","sigungu":null,'
        '"eligibility":"ALL","createdAt":"2026-12-18T09:00:00"},'
        '{"id":2,"type":"SOMETHING_NEW","keyword":"x"},'
        '{"id":3,"type":"EVENT_KEYWORD","keyword":"보수교육"}]',
      );

      final result = await api.getSubscriptions();
      final subscriptions =
          (result as RequestSuccess<List<NotificationSubscription>>).data;
      expect(subscriptions.map((subscription) => subscription.id), [1, 3]);
      expect(subscriptions.first.region, WorkRegion.busan);
      expect(api.requests.last.$2, {'includeVolunteer': 'true'});

      // One kind asked for by name needs no more.
      await api.getSubscriptions(type: NotificationSubscriptionType.jobCompany);
      expect(api.requests.last.$2, {'type': 'JOB_COMPANY'});
    },
  );
}
