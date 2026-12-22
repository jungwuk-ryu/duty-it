import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Company', () {
    test('reads the server field names of a company summary', () {
      final company = Company.fromJson({
        'id': 12,
        'corpNm': '  (주)한빛   메디컬 ',
        'indTpCdNm': '종합병원',
        'busiSize': '중견기업',
        'corpAddr': '(03080) 서울특별시 종로구 대학로 101',
        'activeJobPostingCount': 7,
        'isBookmarked': true,
      });

      expect(company.id, 12);
      expect(company.name, '(주)한빛 메디컬');
      expect(company.industry, '종합병원');
      expect(company.size, '중견기업');
      expect(company.address, '(03080) 서울특별시 종로구 대학로 101');
      expect(company.activeJobPostingCount, 7);
      expect(company.isBookmarked, isTrue);
      // A summary says nothing of these.
      expect(company.bookmarkCount, isNull);
      expect(company.employeeCount, isNull);
      expect(company.business, isEmpty);
    });

    test('reads what a company page adds', () {
      final company = Company.fromJson({
        'id': 3,
        'corpNm': '새빛병원',
        'reperNm': '김대표',
        'busiCont': '의료\n\n보건  서비스',
        'homePg': ' www.saebit.co.kr ',
        'totPsncnt': 1520,
        'bookmarkCount': 41,
        'subscriptionId': 9,
      });

      expect(company.representative, '김대표');
      expect(company.business, '의료 보건 서비스');
      expect(company.homepage, 'www.saebit.co.kr');
      expect(company.employeeCount, 1520);
      expect(company.bookmarkCount, 41);
      expect(company.isBookmarked, isFalse);
    });

    test('a head count no hospital has reads as unknown', () {
      expect(
        Company.fromJson({'id': 5, 'totPsncnt': 19760}).employeeCount,
        isNull,
      );
      expect(
        Company.fromJson({'id': 5, 'totPsncnt': 9800}).employeeCount,
        9800,
      );
    });

    test('blank text and a zero head count read as unknown', () {
      final company = Company.fromJson({
        'id': 4,
        'corpNm': '   ',
        'indTpCdNm': null,
        'homePg': '',
        'busiCont': '..',
        'totPsncnt': 0,
      });

      expect(company.name, isEmpty);
      expect(company.industry, isEmpty);
      expect(company.homepage, isEmpty);
      expect(company.business, isEmpty);
      expect(company.employeeCount, isNull);
    });

    test('keeps its own field names when it is stored and read back', () {
      const company = Company(
        id: 5,
        name: '한빛병원',
        industry: '병원',
        employeeCount: 80,
        activeJobPostingCount: 2,
        isBookmarked: true,
      );

      expect(Company.fromJson(company.toJson()), company);
    });
  });

  group('CompanyPage', () {
    test('knows whether another page follows and how many there are', () {
      final page = CompanyPage.fromJson({
        'content': [
          {'id': 1, 'corpNm': '가'},
          'not a company',
          {'id': 2, 'corpNm': '나'},
        ],
        'pageInfo': {
          'pageNumber': 0,
          'pageSize': 2,
          'totalPages': 3,
          'totalElements': 5,
        },
      });

      expect([for (final company in page.companies) company.id], [1, 2]);
      expect(page.hasNext, isTrue);
      expect(page.total, 5);
    });

    test('the last page has no next one', () {
      final page = CompanyPage.fromJson({
        'content': [
          {'id': 1, 'corpNm': '가'},
        ],
        'pageInfo': {'pageNumber': 2, 'totalPages': 3, 'totalElements': 41},
      });

      expect(page.hasNext, isFalse);
      expect(page.total, 41);
    });

    test('a page without page info is the only page', () {
      final page = CompanyPage.fromJson({
        'content': [
          {'id': 1},
          {'id': 2},
        ],
      });

      expect(page.hasNext, isFalse);
      expect(page.total, 2);
      expect(CompanyPage.fromJson(const {}).companies, isEmpty);
    });
  });

  group('JobPosting company', () {
    test('reads the company it belongs to from the nested company', () {
      final job = JobPosting.fromJson({
        'id': 1,
        'wantedTitle': '병동 간호사 모집',
        'company': {'id': 77, 'corpNm': '한빛병원', 'isBookmarked': true},
      });

      expect(job.companyId, 77);
      expect(job.isCompanyBookmarked, isTrue);
    });

    test('reads a flat company id, and none when it is missing', () {
      final flat = JobPosting.fromJson({
        'id': 1,
        'companyId': 8,
        'companyName': '새빛병원',
      });
      final none = JobPosting.fromJson({'id': 2, 'companyName': '새빛병원'});

      expect(flat.companyId, 8);
      expect(flat.isCompanyBookmarked, isFalse);
      expect(none.companyId, isNull);
      expect(none.isCompanyBookmarked, isFalse);
    });
  });
}
