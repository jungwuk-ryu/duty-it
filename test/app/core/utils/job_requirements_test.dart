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

    test('is taken from long terms that ask for one length', () {
      String? career(List<String> terms, {String field = '경력'}) =>
          JobRequirements.parse(
            career: field,
            certificate: [
              '<공통자격>',
              '- 병역의무자로서 병역기피를 하지 않은 자',
              '- 인사규정에 따른 정년(만 60세)에 도달하지 않은 자',
              '- 인사규정에 따른 임용 결격사유에 해당하지 않는 자',
              '- 최종합격자 발표 이후 임용예정일부터 근무 가능한 자',
              '<필수 자격>',
              '- 간호사 면허증 소지자',
              ...terms,
              '※ 상기 요건을 모두 충족한 자에 한하여 지원 가능',
            ].join('\r\n'),
          ).career?.label;
      expect(career(['- 공고일 기준 임상 간호 경력 3년 이상(병원급 이상)']), '경력 3년 이상');
      expect(career(['- 임상경력 18개월 이상'], field: '신입'), '경력 1년 6개월 이상');
      // The years to look back on, or how old a paper may be, are no career.
      expect(career(['- 최근 5년 이내 임상경력 2년 이상인 자']), '경력 2년 이상');
      expect(career(['- 경력증명서는 3개월 이내 발급분']), '경력');
      // Which of them everyone needs is not certain.
      expect(career(['- 임상경력 3년 이상', '- 투석실 경력 1년 이상']), '경력');
      expect(career(['- 임상경력 3년 이상', '- 병동 1년 이상 근무한 자']), '경력');
      expect(career(['- 임상경력 3년 이상', '- 위 사항 중 하나']), '경력');
      expect(career(['- 전산직은 관련 경력 3년 이상']), '경력');
      expect(career(['- 임상경력 3년 이상 우대']), '경력');
      expect(career(['- 임상경력 3년 이상'], field: '신입, 경력'), '신입·경력');
    });

    test('is both when newcomers are asked for and experience helps', () {
      expect(
        JobRequirements.parse(
          career: '신입',
          preference: '요양병원 경력자 우대',
        ).career!.label,
        '신입·경력',
      );
    });

    test('is in doubt where the text says otherwise', () {
      String? otherwise(String field, String duties) =>
          JobRequirements.parse(career: field, duties: duties).careerOtherwise;

      expect(
        otherwise('관계없음', '모집분야 : 3교대 간호사(경력 1년이상)'),
        '모집분야 : 3교대 간호사(경력 1년이상)',
      );
      expect(otherwise('관계없음', '- 임상경험이 풍부한 자'), '임상경험이 풍부한 자');
      expect(
        otherwise('경력 (최소1년) 필수', '급여: 신규 - 연봉 3,800만원 ~'),
        '급여: 신규 - 연봉 3,800만원 ~',
      );
      expect(
        JobRequirements.parse(career: '관계없음', duties: '경력 3년 이상').headline,
        '경력 조건은 확인이 필요해요',
      );
      // Only a help in the field, and a must in the text.
      for (final duties in [
        '투석실 경력 1년 이상',
        '필수조건 : 감염관리실 업무 1년 이상 경력자',
        '해당분야 3년 이상 경력직',
        '요양원 1년 이상 경력 필요',
      ]) {
        expect(otherwise('경력 (최소1년) 우대', duties), duties, reason: duties);
      }
      // What tells the most of several.
      expect(
        otherwise('경력 (최소7년) 우대', '경력필수 사항\n- 병원 간호경력 7년 이상\n- 경력자만 지원'),
        '병원 간호경력 7년 이상',
      );
      for (final (field, duties) in [
        ('관계없음', '경력 1년 이상 우대'),
        ('관계없음', '신입 / 경력 1년이상'),
        ('관계없음', '경력 3년 이상 수당 별도'),
        ('관계없음', '우대사항\n- 병동 경력 2년 이상\n- 운전 가능자'),
        ('경력 (최소1년) 필수', '신규 개원 병원'),
        ('경력 (최소2년) 필수', '센터장 경력 없어도 가능'),
        ('경력 (최소1년) 우대', '투석실 경력 1년 이상 우대'),
        ('경력 (최소1년) 우대', '1년 이상 경력자 우대'),
        ('경력 (최소1년) 우대', '4. 우대사항\n - 나이트 경력 1년 이상'),
        ('경력 (최소1년) 우대', '경력 우대하여 급여 산정'),
        ('신입, 경력', '경력 1년 이상'),
        ('', '경력 1년 이상'),
      ]) {
        expect(otherwise(field, duties), isNull, reason: '$field / $duties');
      }
      // The next heading ends what only helps.
      const terms = '[우대조건]\n- 투석 경험\n[지원자격]\n- 병동 경력 2년 이상';
      expect(otherwise('관계없음', terms), '병동 경력 2년 이상');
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

    test('do not include what the posting only prefers', () {
      JobRequirements needs(String certificate, String duties) =>
          JobRequirements.parse(certificate: certificate, duties: duties);

      final driver = needs('간호사,자동차운전면허1종보통', '방문간호\n- 운전면허 소지자 우대');
      expect(driver.required, ['간호사 면허']);
      expect(driver.preferred, ['자동차운전면허 1종 보통']);

      // The body prefers a car; it asks for the licence.
      final car = needs('간호사,자동차운전면허2종보통', '운전면허 소지 (차량 소지자 우대)');
      expect(car.required, ['간호사 면허', '자동차운전면허 2종 보통']);

      // What was typed as a must stays one.
      expect(needs('간호사(기타: 운전가능자, 자차필수)', '운전 가능자 우대').required, [
        '간호사 면허',
        '운전가능자',
        '자차',
      ]);
    });

    test('are all only preferred where one word prefers them', () {
      final needs = JobRequirements.parse(
        certificate: '간호사(기타: 영양사, 물리치료사, 작업치료사 우대)',
      );
      expect(needs.required, ['간호사 면허']);
      expect(needs.preferred, ['영양사', '물리치료사', '작업치료사']);
    });

    test('that are told elsewhere are not ticked', () {
      final needs = JobRequirements.parse(certificate: '간호사 면허, 채용공고문 참조');
      expect(needs.required, ['간호사 면허']);
      expect(needs.requiredText, '채용공고문 참조');
    });

    test('are not said again as preferences', () {
      final needs = JobRequirements.parse(
        certificate: '간호사,자동차운전면허1종보통',
        otherPreference: '운전면허증 소지자, 자차 소지자',
      );
      expect(needs.required, ['간호사 면허', '자동차운전면허 1종 보통']);
      expect(needs.preferred, ['자차 소지자']);

      final car = JobRequirements.parse(
        certificate: '간호사(기타: 운전가능자, 자차필수)',
        preference: '운전면허증, 차량소지자',
      );
      expect(car.required, ['간호사 면허', '운전가능자', '자차']);
      expect(car.preferred, isEmpty);

      final licence = JobRequirements.parse(
        career: '경력 (최소2년) 필수',
        certificate: '간호사',
        otherPreference: '- 간호사 자격증 소지\r\n- 간호사 자격증 및 경력\r\n- 투석 경험',
      );
      expect(licence.required, ['간호사 면허', '경력 2년 이상']);
      expect(licence.preferred, ['투석 경험']);
      // Where either will do, the nurse's helps.
      expect(
        JobRequirements.parse(
          certificate: '간호사,간호조무사',
          otherPreference: '간호사 자격증 소지',
        ).preferred,
        ['간호사 자격증 소지'],
      );
    });

    test('that long terms say again are left to them', () {
      const terms =
          'ㅇ「국가유공자 등 예우 및 지원에 관한 법률」에 의한 취업지원대상자: 전형 단계별 5~10% 가산\r\n'
          '→ 가점을 받아 합격한 사람이 선발예정인원의 30%를 넘지 않는 경우에 적용\r\n'
          'ㅇ 장애인: 전형 단계별 5% 가산\r\n'
          '※ 두 가지에 모두 해당하면 그중 유리한 한 가지만 부여\r\n'
          '※ 증빙 서류를 서류전형 때 함께 내지 않으면 가점을 받을 수 없음';
      const law = '국가유공자 등 예우 및 지원에 관한 법률에 의한 취업지원대상자';
      JobRequirements of(String preference) =>
          JobRequirements.parse(preference: preference, otherPreference: terms);
      expect(of('$law, 공통 : 장애인').preferred, isEmpty);
      expect(of('$law, 장애인').preferredText, terms.replaceAll('\r', ''));
      // Short ones are quicker to read, and what the terms leave out stays.
      expect(of('취업지원대상자, 장애인').preferred, ['취업지원대상자', '장애인']);
      expect(of('$law, 의료급여 수급자').preferred, [law, '의료급여 수급자']);
    });

    test('typed among the preferences are no preferences', () {
      final needs = JobRequirements.parse(
        otherPreference: '- 간호사 국가 자격증\r\n- 감염관리 경력\r\n- 만 60세 미만인 자(정년규정)',
      );
      expect(needs.required, ['간호사 면허', '만 60세 미만인 자(정년규정)']);
      expect(needs.preferred, ['감염관리 경력']);
    });

    test('end where the same field turns to preferences', () {
      final needs = JobRequirements.parse(
        certificate:
            '[필수] 아래의 필수사항을 모두 충족하는 자\r\n· 간호사 면허 소지자\r\n'
            '·전 지역 근무 가능자(16개 시·도), 최초 근무지: 광주\r\n\r\n'
            '[우대]\r\n· 응급실 1년 이상 근무 경력자\r\n· 병원선정, 전원 조정 경험자',
      );
      expect(needs.required, ['간호사 면허', '전 지역 근무 가능자(16개 시·도), 최초 근무지: 광주']);
      expect(needs.preferredText, '· 응급실 1년 이상 근무 경력자\n· 병원선정, 전원 조정 경험자');
      expect(needs.requiredText, isNull);

      expect(
        JobRequirements.parse(certificate: '- 간호사 면허 소지자\n- 우대사항 : 요양기관 경력자')
            .preferred,
        ['요양기관 경력자'],
      );
      // What the next job needs is not what the first prefers.
      expect(
        JobRequirements.parse(
          certificate: '1. 병동\n간호사 면허\n[우대]\n병동 경력자\n2. 행정\n[필수]\n운전면허',
        ).preferredText,
        isNull,
      );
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

    test('keep what is no preference off the list of them', () {
      JobRequirements helps(String field, {String other = ''}) =>
          JobRequirements.parse(preference: field, otherPreference: other);

      final elsewhere = helps(
        '우대조건은 공고문을 확인하여 주시기 바랍니다.',
        other: '장애인, 보훈대상자는 관계 법령에 따라 우대합니다.',
      );
      expect(elsewhere.preferred, ['장애인', '보훈대상자']);
      expect(elsewhere.preferredText, '우대조건은 공고문을 확인하여 주시기 바랍니다');

      final below = helps(
        '하단 우대 내용 참조',
        other: '취업지원대상자, 장애인 우대\r\n(보다 자세한 내용은 첨부파일의 공고문을 참조)',
      );
      expect(below.preferred, ['취업지원대상자', '장애인']);
      expect(below.preferredText, isNull);

      expect(helps('', other: '* 지원문의: (02-000-0000)').isEmpty, isTrue);
      expect(helps('', other: '요양병원 경험자 우대,\r\n신규가능').preferred, ['요양병원 경험자']);
      expect(helps('장애인 및 보훈대상자는 관계법에 의거하여 우대').preferred, ['장애인 및 보훈대상자']);
      expect(helps('관련 부서, 진료협력센터 업무 경력자 우대').preferred, [
        '관련 부서·진료협력센터 업무 경력자',
      ]);

      // A sentence is no label.
      final sentence = helps('', other: '성실하신 분이면 충분합니다.');
      expect(sentence.preferred, isEmpty);
      expect(sentence.preferredText, '성실하신 분이면 충분합니다');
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

    test('are empty when a form was left blank', () {
      final numbers = [for (var i = 1; i <= 10; i++) '$i.'].join('\n');
      for (final form in [numbers, numbers.replaceAll('\n', ' ')]) {
        expect(JobRequirements.parse(otherPreference: form).isEmpty, isTrue);
      }
      final rules = List.filled(2, '-' * 90).join('\n');
      expect(JobRequirements.parse(otherPreference: rules).isEmpty, isTrue);
      expect(
        JobRequirements.parse(certificate: '우대사항\n해당\n사항없음').isEmpty,
        isTrue,
      );
    });
  });
}
