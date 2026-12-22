import 'package:duty_it/app/core/utils/job_pay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a posting\'s pay', () {
    test('is shown short, with what it comes to by the year or month', () {
      final monthly = JobPay.parse('월급2,800,000원 이상 ~ 3,200,000원 이하,')!;
      expect(monthly.period, JobPayPeriod.month);
      expect(monthly.amount, '280~320만원');
      expect(monthly.converted, '1년이면 3,360~3,840만원');
      expect(monthly.exact, isNull);
      expect(monthly.text, isNull);

      final yearly = JobPay.parse('연봉37,000,000원 이상,')!;
      expect(yearly.amount, '3,700만원 이상');
      expect(yearly.converted, '한 달이면 약 308만원 이상');
    });

    test('names one amount once when both ends are the same', () {
      expect(JobPay.parse('월급2,500,000원 이상 ~ 2,500,000원 이하,')!.amount, '250만원');
    });

    test('says "약" and keeps the exact amount when it is rounded', () {
      final pay = JobPay.parse('월급2,356,880원 이상 ~ 2,356,880원 이하,')!;
      expect(pay.amount, '약 235만원');
      expect(pay.exact, '2,356,880원');
    });

    test('does not turn hourly or daily pay into months', () {
      final hourly = JobPay.parse('시급35,000원 이상,')!;
      expect(hourly.amount, '35,000원 이상');
      expect(hourly.converted, isNull);
      expect(hourly.exact, isNull);

      final daily = JobPay.parse('일급90,000원 이상 ~ 120,000원 이하,')!;
      expect(daily.amount, '9~12만원');
      expect(daily.converted, isNull);
    });

    test('notes a bonus, a later change and tax', () {
      final pay = JobPay.parse(
        '연봉38,000,000원 이상 ~ 40,000,000원 이하, 상여금 : 110(미 포함) , '
        '면접 후 재조정 가능',
      )!;
      expect(pay.amount, '3,800~4,000만원');
      expect(pay.bonus, '110%');
      expect(pay.isNegotiable, isTrue);
      expect(pay.text, isNull);
      expect(JobPay.parse('월 3,480,000원(세전)')!.isBeforeTax, isTrue);
    });

    test('is read out of free text, which is then kept', () {
      final pay = JobPay.parse('4,700만원~ (경력에 따른 추가, 월 N 6개 기준)')!;
      expect(pay.period, JobPayPeriod.year);
      expect(pay.amount, '4,700만원 이상');
      expect(pay.text, '4,700만원~ (경력에 따른 추가, 월 N 6개 기준)');

      expect(JobPay.parse('230만원/월')!.amount, '230만원');
      expect(JobPay.parse('연봉 1억 2,000만원'), isNull);
    });

    test('is in doubt where the text names another amount', () {
      String? otherwise(String field, String duties) =>
          JobPay.otherwise(JobPay.parse(field), duties);

      for (final (field, duties) in [
        ('월급2,250,000원 이상,', '급여: 월300만원 이상'),
        ('월급3,100,000원 이상,', 'D/E 간호사 :260만원 (E3 포함)'),
        ('시급10,320원 이상,', '급여 :270만원 이상'),
        ('월급2,150,000원 이상,', '간호사: 2,356,880원(월급)'),
        ('연봉40,000,000원 이상,', '3교대 - 연봉 4,200만원'),
        ('월급3,300,000원 이상 ~ 3,500,000원 이하,', '급여 조건: 월 320~350만원'),
      ]) {
        expect(otherwise(field, duties), duties, reason: field);
      }
    });

    test('is not in doubt over the same amount or over extras', () {
      String? otherwise(String field, String duties) =>
          JobPay.otherwise(JobPay.parse(field), duties);

      for (final (field, duties) in [
        ('월급3,000,000원 이상,', '급여 : 월 300만원'),
        ('월급3,000,000원 이상,', '연봉 3,600만원'),
        ('연봉36,000,000원 이상,', '월급 300만원'),
        ('월급2,356,880원 이상,', '급여 : 월 236만원'),
        ('월급2,800,000원 이상 ~ 3,200,000원 이하,', '급여 : 월 300만원'),
        ('월급3,000,000원 이상,', '수습기간 급여 270만원'),
        ('월급3,000,000원 이상,', '상여금 연 200만원, 퇴직급여 별도'),
        ('월급3,000,000원 이상,', '간호조무사 : 250만원'),
        ('월급3,000,000원 이상,', '급여일 : 매월 10일'),
        ('월급3,000,000원 이상,', '급여수당 : 야간 1회 5만원'),
      ]) {
        expect(otherwise(field, duties), isNull, reason: '$field / $duties');
      }
    });

    test('is told from pay that is not named', () {
      expect(JobPay.isNamedIn('신규간호사 연 4,000~5,000만원'), isTrue);
      expect(JobPay.isNamedIn('신입 예상 연봉 45,000,000'), isTrue);
      expect(JobPay.isNamedIn('나이트 수당 1개당 9만원'), isFalse);
      expect(JobPay.isNamedIn('일반직 6급'), isFalse);
      expect(JobPay.isNamedIn('회사 내규에 따름'), isFalse);
    });

    test('is not guessed at', () {
      for (final text in [
        '',
        '회사 내규에 따름',
        '면접 후 결정',
        '나이트 수당 1개당 9만원',
        '신규간호사 연 4,000~5,000만원',
        '간호직 연 3,275만원 + α수준, 보건직 연 3,051만원 + α수준',
        // Too little or too much for its period.
        '연봉 380,000원',
        '월급 35,000,000원 이상 ~ 40,000,000원 이하',
      ]) {
        expect(JobPay.parse(text), isNull, reason: text);
      }
    });
  });
}
