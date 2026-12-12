import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/models/subscription_keyword.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The same cases as the server's KeywordMatcherTest, so both read a
  // keyword alike.
  group('a keyword matches as it does on the server', () {
    const matching = {
      '중환자실': '중환자 실 간호사 모집',
      '중환자 실': '중환자실 간호사 모집',
      'ICU': '내과 icu 전담 간호사',
      'ＩＣＵ': '내과 ICU 전담 간호사',
      '(주)한빛': '주식회사 한빛 주한빛 간호사',
      '신규 간호사': '2026년 간호사(신규) 채용',
      '간호사 서울': '서울 지역 간호사',
    };
    for (final MapEntry(key: keyword, value: title) in matching.entries) {
      test('‘$keyword’ matches ‘$title’', () {
        expect(SubscriptionKeyword.matches(keyword, [title]), isTrue);
      });
    }

    const notMatching = {
      '부산 간호사': '서울 간호사 채용',
      '응급실': '중환자실 간호사',
      '!!!': '아무 공고',
      '': '아무 공고',
    };
    for (final MapEntry(key: keyword, value: title) in notMatching.entries) {
      test('‘$keyword’ does not match ‘$title’', () {
        expect(SubscriptionKeyword.matches(keyword, [title]), isFalse);
      });
    }

    test('words may sit in different fields but never join across them', () {
      const fields = ['병동 간호사 채용', null, '서울특별시 강남구'];

      expect(SubscriptionKeyword.matches('서울 간호사', fields), isTrue);
      expect(SubscriptionKeyword.matches('채용서울', fields), isFalse);
    });
  });

  test('a keyword is stored trimmed, with single spaces', () {
    expect(SubscriptionKeyword.clean('  서울\t 간호사 \n'), '서울 간호사');
  });

  test('keywords with the same words are the same condition', () {
    expect(
      SubscriptionKeyword.identity('Seoul  간호사'),
      SubscriptionKeyword.identity('간호사 seoul'),
    );
    expect(
      SubscriptionKeyword.identity('ＩＣＵ'),
      SubscriptionKeyword.identity('icu'),
    );
    expect(
      SubscriptionKeyword.identity('중환자실'),
      isNot(SubscriptionKeyword.identity('중환자 실')),
    );
    expect(SubscriptionKeyword.identity('?! ~'), isEmpty);
    expect(SubscriptionKeyword.words('간호사 간호사, 서울'), ['간호사', '서울']);
  });

  group('a draft is a duplicate of one with the same condition', () {
    NotificationSubscriptionDraft keyword(
      String keyword, [
      NotificationSubscriptionType type =
          NotificationSubscriptionType.jobKeyword,
    ]) => NotificationSubscriptionDraft(type: type, keyword: keyword);

    test('whatever its spacing, case or word order', () {
      expect(keyword('ICU 신규').key, keyword(' 신규   icu ').key);
      expect(keyword('ICU').key, isNot(keyword('ICU 신규').key));
    });

    test('but not across event and job keywords', () {
      expect(
        keyword('ICU').key,
        isNot(keyword('ICU', NotificationSubscriptionType.eventKeyword).key),
      );
    });

    test('hosts and companies are told apart by id', () {
      const host = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventHost,
        host: Host(id: 3, name: '병원간호사회'),
      );
      const company = NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.jobCompany,
        company: NotificationCompany(id: 3, name: '한빛병원'),
      );

      expect(host.key, 'EVENT_HOST:3');
      expect(company.key, 'JOB_COMPANY:3');
    });
  });
}
