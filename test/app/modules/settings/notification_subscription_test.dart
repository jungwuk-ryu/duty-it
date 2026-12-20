import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a type alert keeps the exact type and its name', () {
    final subscription = NotificationSubscription.fromJson({
      'id': 1,
      'type': 'EVENT_TYPE',
      'eventType': 'TRAINING',
      'eventTypeCode': 'INTERNSHIP',
      'eventTypeName': '인턴십·수련',
    });
    final draft = subscription.toDraft();
    expect(draft.eventTypeCode, 'INTERNSHIP');
    expect(draft.key, 'EVENT_TYPE:INTERNSHIP');
    expect(draft.label, '인턴십·수련');
  });

  test('a type alert from a server before the type list uses its type', () {
    final draft = NotificationSubscription.fromJson({
      'id': 2,
      'type': 'EVENT_TYPE',
      'eventType': 'CONTINUING_EDUCATION',
    }).toDraft();
    expect(draft.eventTypeCode, 'CONTINUING_EDUCATION');
    expect(draft.eventTypeName, isNull);
    expect(draft.label, '보수교육');
  });

  test('a new type alert names the type for both server versions', () {
    const draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.eventType,
      eventTypeCode: 'INTERNSHIP',
      eventTypeName: '인턴십·수련',
    );
    expect(draft.toCreateJson(), {
      'type': 'EVENT_TYPE',
      'eventTypeCode': 'INTERNSHIP',
      'eventType': 'INTERNSHIP',
    });
    expect(
      const NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventKeyword,
        keyword: ' 학회 ',
      ).toCreateJson(),
      {'type': 'EVENT_KEYWORD', 'keyword': '학회'},
    );
  });

  group('a volunteer condition', () {
    test('reads its organization, region and who it is for', () {
      final organization = NotificationSubscription.fromJson({
        'id': 1,
        'type': 'VOLUNTEER_ORGANIZATION',
        'volunteerOrganization': {'id': 39, 'name': ' 대한중앙의료봉사회 '},
        'eligibility': 'NURSING_STUDENT',
        'createdAt': '2026-12-18T09:00:00',
      });
      expect(organization.type.isVolunteer, isTrue);
      expect(organization.volunteerOrganization?.id, 39);
      expect(organization.volunteerOrganization?.name, '대한중앙의료봉사회');
      expect(organization.eligibility, VolunteerEligibility.nursingStudent);

      final region = NotificationSubscription.fromJson({
        'id': 2,
        'type': 'VOLUNTEER_REGION',
        'region': 'SEOUL',
        'sigungu': ' 종로구 ',
        'eligibility': 'SOMETHING_NEW',
      });
      expect(region.region, WorkRegion.seoul);
      expect(region.sigungu, '종로구');
      expect(region.eligibility, isNull);
      expect(region.toDraft().label, '서울 종로구');

      final keyword = NotificationSubscription.fromJson({
        'id': 3,
        'type': 'VOLUNTEER_KEYWORD',
        'keyword': '의료봉사',
        'eligibility': 'NURSE',
      });
      expect(keyword.type.isKeyword, isTrue);
      expect(keyword.toDraft().eligibility, VolunteerEligibility.nurse);
    });

    test('is the same condition whoever it is for', () {
      const forStudents = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerKeyword,
        keyword: ' 호스피스  간호 ',
        eligibility: VolunteerEligibility.nursingStudent,
      );
      const forNurses = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerKeyword,
        keyword: '간호 호스피스',
        eligibility: VolunteerEligibility.nurse,
      );
      expect(forStudents.key, forNurses.key);

      // A district is a condition of its own beside its whole region.
      const seoul = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerRegion,
        region: WorkRegion.seoul,
      );
      const jongno = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerRegion,
        region: WorkRegion.seoul,
        sigungu: '종로구',
      );
      expect(seoul.key, isNot(jongno.key));
      expect(seoul.label, '서울');
    });

    test('is saved for everyone unless told otherwise', () {
      const organization = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerOrganization,
        volunteerOrganization: VolunteerOrganizationRef(id: 39, name: '봉사회'),
      );
      expect(organization.toCreateJson(), {
        'type': 'VOLUNTEER_ORGANIZATION',
        'volunteerOrganizationId': 39,
        'eligibility': 'ALL',
      });

      const region = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerRegion,
        region: WorkRegion.gyeonggi,
        sigungu: ' 수원시 ',
      );
      expect(
        region.withEligibility(VolunteerEligibility.nurse).toCreateJson(),
        {
          'type': 'VOLUNTEER_REGION',
          'region': 'GYEONGGI',
          'sigungu': '수원시',
          'eligibility': 'NURSE',
        },
      );
    });

    test('leaves other conditions without whom they are for', () {
      const keyword = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '보수교육',
      );
      final json = keyword
          .withEligibility(VolunteerEligibility.nurse)
          .toCreateJson();
      expect(json, {'type': 'EVENT_KEYWORD', 'keyword': '보수교육'});

      const type = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventType,
        eventTypeCode: 'INTERNSHIP',
        eventTypeName: '인턴십·수련',
      );
      final typed = type.withEligibility(VolunteerEligibility.nurse);
      expect(typed.key, type.key);
      expect(typed.label, '인턴십·수련');
      expect(typed.toCreateJson(), type.toCreateJson());
    });
  });
}
