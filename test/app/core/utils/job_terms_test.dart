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
