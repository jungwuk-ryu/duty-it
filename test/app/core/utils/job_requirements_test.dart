import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the career a posting asks for', () {
    test('uses the words of the list', () {
      String? label(String raw) => JobCareer.parse(raw)?.label;
      expect(label('관계없음'), '경력무관');
      expect(label('신입, 경력'), '신입·경력');
      expect(label('경력, 무관'), '신입·경력');
      expect(label('경력 (최소2년) 필수'), '경력 2년 이상');
      expect(label('경력 (최소1년6개월 이상) 우대'), '경력 1년 6개월 이상 우대');
      expect(label('경력 (12개월 이상) 필수'), '경력 1년 이상');
      expect(label('경력'), '경력');
      expect(label(''), isNull);
    });

    test('takes newcomers unless experience is required', () {
      expect(JobCareer.parse('경력 (최소2년) 우대')!.takesNewcomers, isTrue);
      expect(JobCareer.parse('경력 (최소2년) 필수')!.takesNewcomers, isFalse);
    });

    test('is taken from the requirements when they say more', () {
      JobCareer? career(String field, String certificate) =>
          JobRequirements.parse(career: field, certificate: certificate).career;
      expect(career('경력', '간호사 면허증 소지자, 임상경력 3년 이상')!.label, '경력 3년 이상');
      // The field says newcomers, the requirement does not.
      expect(career('신입', '간호사 면허증, 투석 경력 2년 이상')!.label, '경력 2년 이상');
      // Either will do, so the least is what it takes.
      expect(
        career('경력', '임상경력 3년 이상 또는 전담간호사 경력 1년 6개월 이상')!.label,
        '경력 1년 6개월 이상',
      );
      // "3년제" is schooling.
      expect(career('경력', '전문학사(3년제) 이상, 병동 경력자')!.label, '경력');
      // What is asked of nurses, among others.
      expect(
        career('신입', '관련 경력 2년 이상(간호사는 병원급 이상 경력 1년 이상 필요)')!.label,
        '경력 1년 이상',
      );
    });

    test('is not what only one of the teams asks for', () {
      JobRequirements needs(String certificate) =>
          JobRequirements.parse(career: '경력', certificate: certificate);
      final one = needs('간호사 면허증 소지자. 수술팀은 임상경력 3년 이상, 전담 1년 이상');
      expect(one.career!.label, '경력');
      expect(one.required, ['간호사 면허', '수술팀은 임상경력 3년 이상, 전담 1년 이상']);

      final each = needs('수간호사: 관리자 경력 3년 이상; 외래간호사: 임상경력 1년 이상');
      expect(each.career!.label, '경력');

      final same = needs('병동: 경력 1년 이상, 전문학사 이상. 인공신장실: 경력 1년 이상');
      expect(same.career!.label, '경력 1년 이상');
    });
  });

  group('requirements', () {
    test('are kept apart from what only helps', () {
      final needs = JobRequirements.parse(
        career: '경력 (최소1년) 우대',
        education: '대졸(2~3년)-대졸(4년)',
        certificate: '간호사(기타: 운전면허증 소지자 우대)',
        major: '간호학(학과 : 간호학과) 간호학(학과 : 간호대학)',
        computer: '문서작성 (워드프로세스 활용),기타(EMR 사용 가능자)',
        preference: '차량소지자',
        otherPreference: '*요양병원 및 종합병원 근무자 우대',
      );
      expect(needs.required, ['간호사 면허', '전문대졸 이상']);
      expect(needs.preferred, [
        '경력 1년 이상',
        '운전면허증 소지자',
        '간호학 전공',
        '워드 등 문서 작성',
        'EMR 사용 가능자',
        '차량 소지자',
        '요양병원 및 종합병원 근무자',
      ]);
    });

    test('join licences where either will do', () {
      expect(JobRequirements.parse(certificate: '간호사,간호조무사').required, [
        '간호사 또는 간호조무사',
      ]);
    });

    test('put what everyone has to meet last and drop what asks nothing', () {
      final needs = JobRequirements.parse(
        certificate:
            '남자는 군필 또는 면제자, 간호사 면허증 소지자(필수); 성별·나이 무관, '
            '3교대 근무 가능자',
      );
      expect(needs.required, ['간호사 면허', '3교대 근무 가능자', '남자는 군필 또는 면제자']);
      expect(JobRequirements.parse(certificate: '간호사 면허 소지자(신입 가능)').required, [
        '간호사 면허',
      ]);
    });

    test('are told by team, even by one that asks nothing', () {
      final needs = JobRequirements.parse(
        career: '경력, 무관',
        certificate: '외래 전담간호사: 임상경력 3년 이상. 수술실 전담간호사: 경력무관(신규 지원 가능)',
      );
      expect(needs.headline, '신입도 경력도 지원할 수 있어요');
      expect(needs.required, [
        '외래 전담간호사: 임상경력 3년 이상',
        '수술실 전담간호사: 경력무관(신규 지원 가능)',
      ]);
    });

    test('are found among the preferences', () {
      final needs = JobRequirements.parse(
        career: '경력',
        certificate: '간호사 면허 소지자',
        preference: '외래간호사: 병원 근무 경력자 우대. 전담간호사: 임상경력 3년 이상 필수',
      );
      expect(needs.required, contains('전담간호사: 임상경력 3년 이상'));
      expect(needs.preferred, ['외래간호사: 병원 근무 경력자']);
    });

    test('of which any one will do are not ticked one by one', () {
      const text = '호스피스전문간호사, 호스피스 2년 이상 경력 간호사, 방문간호 3년 이상 경력 간호사 중 최소 1가지';
      final needs = JobRequirements.parse(certificate: text);
      expect(needs.required, isEmpty);
      expect(needs.requiredText, text);
      expect(needs.career, isNull);
    });

    test('that are long prose stay as they were written', () {
      final prose = [
        for (var i = 1; i <= 6; i++) '$i. 임용예정일부터 근무할 수 있고 결격사유가 없는 사람',
      ].join('\r\n');
      final needs = JobRequirements.parse(certificate: prose);
      expect(needs.required, isEmpty);
      expect(needs.requiredText, prose.replaceAll('\r\n', '\n'));
    });

    test('do not mistake benefits for preferences', () {
      final needs = JobRequirements.parse(
        otherPreference: '1. 교육비 지원\r\n2. 명절 수당\r\n3. 장기근속자 포상',
      );
      expect(needs.preferred, isEmpty);
      expect(needs.perksText, contains('명절 수당'));
    });

    test('take a list of preferences apart, praise and all', () {
      expect(
        JobRequirements.parse(otherPreference: '요양원 근무 경력자 우대, 요양병원 근무경력자 우대')
            .preferred,
        ['요양원 근무 경력자', '요양병원 근무경력자'],
      );
      // Public institutions fill in both fields with the same list.
      expect(
        JobRequirements.parse(
          preference: '취업지원대상자, 장애인',
          otherPreference: '취업지원대상자, 장애인',
        ).preferred,
        ['취업지원대상자', '장애인'],
      );
      expect(
        JobRequirements.parse(otherPreference: '복지시설, 요양시설 등 근무자 우대').preferred,
        ['복지시설, 요양시설 등 근무자'],
      );
    });

    test('say who can apply in a sentence', () {
      String headline(String career) =>
          JobRequirements.parse(career: career).headline;
      expect(headline('관계없음'), '경력이 없어도 지원할 수 있어요');
      expect(headline('신입, 경력'), '신입도 경력도 지원할 수 있어요');
      expect(headline('경력 (최소1년) 필수'), '경력 1년 이상이 필요해요');
      expect(headline('경력 (최소1년) 우대'), '경력이 있으면 더 좋아요');
      expect(headline(''), '이런 분을 찾고 있어요');
    });

    test('are empty when the posting says nothing', () {
      expect(
        JobRequirements.parse(
          career: '관계없음',
          education: '학력무관',
          preference: '해당없음',
          otherPreference: '.',
        ).isEmpty,
        isTrue,
      );
    });
  });
}
