import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('job card location uses a short region and district', () {
    expect(JobListSummary.location('(27191) 충청북도 제천시 북부로13길 94'), '충북 제천시');
    expect(
      JobListSummary.location('(58642)  전남광주통합특별시 목포시 영산로 519'),
      '전남광주 목포시',
    );
  });

  test('job card location does not call a missing workplace undecided', () {
    expect(JobListSummary.location(''), '근무지 미등록');
  });

  test('job card location counts the regions of a posting open in several', () {
    const several = '서울, 부산, 경기도';
    expect(JobListSummary.location(several), '서울 외 2곳');
    expect(JobListSummary.places(several), ['서울', '부산', '경기']);
    // An address can hold commas too.
    const address = '서울특별시 중구 듀잇로 1, 2층 (듀잇동, 듀잇빌딩)';
    expect(JobListSummary.location(address), '서울 중구');
    expect(JobListSummary.places(address), isEmpty);
    expect(JobListSummary.places('경기도'), isEmpty);
    expect(JobListSummary.places('서울, , 부산'), isEmpty);
  });

  test('job card career uses the same wording as the web', () {
    expect(JobListSummary.career('관계없음'), '경력무관');
    expect(JobListSummary.career('경력 (최소2년) 우대'), '경력 2년 이상 우대');
  });

  test('job card salary converts won and collapses a range', () {
    expect(JobListSummary.salary('월급3,250,000원 이상'), '월 325만원 이상');
    expect(
      JobListSummary.salary('월급2,300,000원 이상 ~ 2,800,000원 이하'),
      '월 230~280만원',
    );
  });
}
