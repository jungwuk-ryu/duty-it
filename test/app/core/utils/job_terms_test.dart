import 'package:duty_it/app/core/utils/job_contract.dart';
import 'package:duty_it/app/core/utils/job_station.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/job_welfare.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a contract', () {
    test('is said in everyday words', () {
      final open = JobContract.parse('기간의 정함이 없는 근로계약/ 파견근로 비희망/ 대체인력채용 비희망')!;
      expect(open.label, '정규직');
      expect(open.notes, isEmpty);

      final fixed = JobContract.parse(
        '기간의 정함이 있는 근로계약(시간(선택)제)12 개월/ 계약기간 만료 후 '
        '상용직전환검토/ 파견근로 비희망/ 대체인력채용 희망',
      )!;
      expect(fixed.label, '계약직');
      expect(fixed.notes, ['12개월', '정규직 전환 검토', '시간제', '대체인력']);
    });

    test('keeps several kinds', () {
      expect(JobContract.parse('정규직, 계약직')!.label, '정규직·계약직');
      expect(JobContract.parse(' '), isNull);
    });

    test('without an end but by the hour is not called full-time', () {
      final part = JobContract.parse('기간의 정함이 없는 근로계약(시간(선택)제)')!;
      expect(part.label, '시간제');
      expect(part.notes, ['기간 제한 없음']);
    });

    test('is the nurses\' own where a title has several', () {
      String? label(String field, String title) =>
          JobContract.parse(field, title: title)?.label;

      expect(label('계약직, 정규직', '듀잇병원 직원(계약직 야간전담간호사, 정규직 간호조무사) 모집'), '계약직');
      expect(label('계약직, 정규직', '직원(계약직 약사, 정규직 간호사) 모집'), '정규직');
      expect(label('정규직, 계약직', '정규직 조리사, 계약직(사무보조원, 간호사, 보조원(고령)) 채용'), '계약직');
      expect(label('기타', '돌봄의료센터 간호사(비정규직) 신규채용'), '비정규직');
      expect(label('정규직, 기타', '정규직 및 비정규직 간호사 채용'), '정규직·비정규직');
      expect(label('', '비정규직 육아대체 간호사 채용'), '비정규직');
      // A title that does not tell leaves what was registered.
      expect(label('정규직, 계약직', '간호사 채용'), '정규직·계약직');
      expect(label('정규직', '계약직 간호사 채용'), '정규직');
    });

    test('for a while says how long, and what may follow', () {
      final contract = JobContract.parse(
        '임시직, 정규직',
        title: '[임시직3개월 / 정규직전환] 외래 전담간호사 채용',
      )!;
      expect(contract.label, '임시직');
      expect(contract.notes, ['3개월', '정규직 전환']);
      expect(contract.endsWithinYear, isFalse);

      bool ends(String field) => JobContract.parse(field)!.endsWithinYear;
      expect(ends('기간의 정함이 있는 근로계약 3 개월/ 파견근로 비희망'), isTrue);
      expect(ends('기간의 정함이 있는 근로계약 12 개월/ 파견근로 비희망'), isFalse);
      expect(ends('기간의 정함이 있는 근로계약 3 개월/ 계약기간 만료 후 상용직전환검토'), isFalse);
      expect(ends('기간의 정함이 없는 근로계약'), isFalse);
    });

    test('is in doubt where the text says otherwise', () {
      String? otherwise(String field, String duties) =>
          JobContract.parse(field, duties: duties)?.otherwise;
      const open = '기간의 정함이 없는 근로계약';
      const fixed = '기간의 정함이 있는 근로계약 24 개월';

      expect(otherwise(fixed, '근무형태 : 정규직'), '근무형태 : 정규직');
      expect(otherwise(open, '- 계약직 (채용일~2027.03.31) : 1명'), isNotNull);
      expect(otherwise(open, '수습 3개월 후 정규직 전환 고려'), isNotNull);
      expect(otherwise(fixed, '고용형태\n정규직(수습 3개월)'), '정규직(수습 3개월)');
      expect(otherwise(fixed, '고용형태 : 계약직 12개월'), '고용형태 : 계약직 12개월');
      for (final (field, duties) in [
        (open, '고용형태 : 정규직(수습 3개월)'),
        (fixed, '고용형태 : 계약직 24개월'),
        (fixed, '근무 평가에 따라 정규직으로 전환될 수 있습니다'),
        (fixed, '병동 간호사와 함께 일합니다'),
        ('정규직, 계약직', '고용형태 : 계약직'),
      ]) {
        expect(otherwise(field, duties), isNull, reason: '$field / $duties');
      }
    });
  });

  group('welfare', () {
    test('leads with a dormitory and a bus', () {
      final welfare = JobWelfare.parse(
        insurance: '국민연금 고용보험 산재보험 의료보험',
        retirement: '퇴직연금',
        others: '통근버스,기숙사,기타(직원 식당 및 카페(무상), 4대보험 가입, 기숙사 제공)',
      );
      expect(welfare.headline, '기숙사와 통근버스가 있어요');
      expect(welfare.perks, ['통근버스', '기숙사', '직원 식당 및 카페(무상)']);
      expect(welfare.insurance, '4대 보험');
      expect(welfare.retirement, '퇴직연금');
      expect(welfare.text, isNull);
    });

    test('names the insurance when it is not all four', () {
      final welfare = JobWelfare.parse(
        insurance: '고용보험 산재보험',
        retirement: '해당없음',
      );
      expect(welfare.insurance, '고용보험·산재보험');
      expect(welfare.retirement, isNull);
      expect(welfare.headline, '고용보험·산재보험이 있어요');
    });

    test('keeps long text and what was typed elsewhere', () {
      final welfare = JobWelfare.parse(
        others: '교육비 지원',
        alsoTyped: '명절수당은 1년 이상 근무하면 기본급의 25%, 그 전에는 10%',
      );
      expect(welfare.perks, ['교육비 지원']);
      expect(welfare.text, '명절수당은 1년 이상 근무하면 기본급의 25%, 그 전에는 10%');
    });

    test('is empty when the posting says nothing', () {
      expect(
        JobWelfare.parse(retirement: '해당없음', others: '기타(.)').isEmpty,
        isTrue,
      );
    });
  });

  group('a station', () {
    JobStation? parse(String text, {String address = '경기도 고양시 일산동구 중앙로 1'}) =>
        JobStation.parse(text, address: address);

    test('is split into its line, name, exit and distance', () {
      final station = parse('3호선 정발산 2번출구 500M')!;
      expect(station.line, '3호선');
      expect(station.name, '정발산역');
      expect(station.exit, '2번 출구');
      expect(station.distance, '500m');
    });

    test('may have no exit, or "역" of its own', () {
      final station = parse('2호선 동백  ')!;
      expect(station.name, '동백역');
      expect(station.exit, isNull);
      expect(station.distance, isNull);
      expect(parse('8호선 다산역 4번출구 1KM')!.name, '다산역');
      expect(parse('김포골드라인 사우(김포시청) 3번출구 500M')!.name, '사우(김포시청)역');
      expect(parse(''), isNull);
      expect(parse('버스 10분'), isNull);
    });

    test('is not near a hospital in a city without a subway', () {
      const station = '1호선 동대구역 1번출구 10M';
      expect(parse(station, address: '경상북도 포항시 북구 장량로 1'), isNull);
      expect(parse(station, address: '경상북도 경산시 중앙로 1'), isNotNull);
      expect(parse(station, address: '경상북도 포항시 북구 서울대로 1'), isNull);
    });
  });

  group('typed text', () {
    test('is split outside brackets only', () {
      expect(JobText.items('면허증 사본(원본, 1부), 자격증; 등본\r\n- 이력서'), [
        '면허증 사본(원본, 1부)',
        '자격증',
        '등본',
        '이력서',
      ]);
    });

    test('that says nothing is empty', () {
      for (final text in ['.', ' - ', '없음', '해당 사항 없음', '..,']) {
        expect(JobText.clean(text), '', reason: text);
        expect(JobText.block(text), isNull, reason: text);
      }
    });
  });
}
