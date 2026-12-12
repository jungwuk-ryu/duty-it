import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a company name', () {
    test('drops the legal form before it', () {
      expect(CompanyText.plainName('(주)한빛'), '한빛');
      expect(CompanyText.plainName('㈜ 한빛'), '한빛');
      expect(CompanyText.plainName('주식회사 한빛메디컬'), '한빛메디컬');
      expect(CompanyText.plainName('의료법인 (재)새빛의료재단'), '새빛의료재단');
      expect(CompanyText.plainName(' 서울대학교병원 '), '서울대학교병원');
    });

    test('keeps a name that is nothing but a legal form', () {
      expect(CompanyText.plainName('주식회사'), '주식회사');
    });

    test('shows its first letter or digit as the mark', () {
      expect(CompanyText.initial('(주)한빛'), '한');
      expect(CompanyText.initial('주식회사 icu케어'), 'I');
      expect(CompanyText.initial('"365" 의원'), '3');
      // A name that is only a legal form keeps it.
      expect(CompanyText.initial('(주)'), '주');
      expect(CompanyText.initial('---'), '?');
      expect(CompanyText.initial(''), '?');
    });
  });

  group('where a company is', () {
    test('reads as the job list says it', () {
      const company = Company(
        id: 1,
        industry: '종합병원',
        address: '(03080) 서울특별시 종로구 대학로 101',
      );

      expect(CompanyText.region(company), '서울 종로구');
      expect(CompanyText.meta(company), '종합병원 · 서울 종로구');
    });

    test('is shown without the postal code before it', () {
      String address(String value) =>
          CompanyText.address(Company(id: 1, address: value));

      expect(address('(03080) 서울특별시 종로구 대학로 101'), '서울특별시 종로구 대학로 101');
      expect(address('48110 부산광역시 해운대구 세실로 48'), '부산광역시 해운대구 세실로 48');
      expect(address('서울특별시 중구 세종대로 110'), '서울특별시 중구 세종대로 110');
      expect(address('(03080)'), isEmpty);
    });

    test('is left out when the address is unknown', () {
      const company = Company(id: 1, industry: '의원');

      expect(CompanyText.region(company), isNull);
      expect(CompanyText.meta(company), '의원');
      expect(CompanyText.meta(const Company(id: 2)), isEmpty);
    });
  });

  test('counts read with thousands separators', () {
    expect(CompanyText.count(0), '0');
    expect(CompanyText.count(999), '999');
    expect(CompanyText.count(1000), '1,000');
    expect(CompanyText.count(1234567), '1,234,567');
    expect(
      CompanyText.employees(const Company(id: 1, employeeCount: 1520)),
      '직원 1,520명',
    );
    expect(CompanyText.employees(const Company(id: 1)), isNull);
  });

  group('a homepage', () {
    Uri? homepage(String value) =>
        CompanyText.homepage(Company(id: 1, homepage: value));

    test('opens over https when the server leaves out the scheme', () {
      expect(homepage('www.hanbit.co.kr'), Uri.parse('https://www.hanbit.co.kr'));
      expect(homepage('http://hanbit.or.kr/'), Uri.parse('http://hanbit.or.kr/'));
    });

    test('is no link when it is not one', () {
      expect(homepage(''), isNull);
      expect(homepage('없음'), isNull);
      expect(homepage('홈페이지 준비 중'), isNull);
      expect(homepage('localhost'), isNull);
    });

    test('reads without its scheme, www or a bare slash', () {
      expect(
        CompanyText.homepageLabel(Uri.parse('https://www.hanbit.co.kr/')),
        'hanbit.co.kr',
      );
      expect(
        CompanyText.homepageLabel(Uri.parse('https://hanbit.co.kr/recruit')),
        'hanbit.co.kr/recruit',
      );
    });
  });
}
