import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_label.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
  tearDown(() => JobPostingX.clock = DateTime.now);

  test('a line names who hires, then what for', () {
    (String, String) named(String company, String title) {
      final listing = JobListing.of(
        JobPosting(id: 1, companyName: company, title: title),
      );
      return (listing.employer, listing.title);
    }

    expect(named('의료법인 한빛병원', '한빛병원 병동 간호사 모집'), ('한빛병원', '병동 간호사 모집'));
    // The name leaves its bracket behind.
    expect(named('한빛의원', '(한빛의원) 외래 간호사 모집').$2, isNot(startsWith(')')));
    expect(named('한빛의원', '한빛의원) 외래 간호사 모집').$2, '외래 간호사 모집');
    // Another workplace of the employer's stays.
    expect(named('한빛의료재단', '무지개병원 간호사 모집').$2, '무지개병원 간호사 모집');
    expect(named('한빛병원', '한빛병원').$2, '한빛병원', reason: 'there is no more');
    expect(named('', '병동 간호사 모집'), ('', '병동 간호사 모집'));
  });

  group('pay', () {
    String? pay(String raw) =>
        JobListing.of(JobPosting(id: 1, salaryDescription: raw)).pay;

    test('leads with what it is counted by', () {
      expect(pay('월급 280만원 이상 ~ 320만원 이하'), '월 280~320만원');
      expect(pay('연봉 3,700만원 이상'), '연 3,700만원 이상');
      expect(pay('시급 12,000원'), '시급 12,000원');
    });

    test('is left out where no amount is named', () {
      for (final raw in ['', '회사 내규에 따름', '면접 후 결정', '나이트 수당 1개당 9만원']) {
        expect(pay(raw), isNull, reason: raw);
      }
      expect(pay('신규간호사 연 4,000~5,000만원'), '신규간호사 연 4,000~5,000만원');
      expect(
        pay('기본급(본급): 1호봉 2,808,810원 / 2호봉 3,047,530원(명절휴가비 별도지급)'),
        isNull,
        reason: 'too long for a row',
      );
    });

    test('is in doubt where the posting names another', () {
      JobListing listing(String duties) => JobListing.of(
        JobPosting(id: 1, salaryDescription: '월급 225만원 이상', jobCont: duties),
      );
      expect(listing('급여: 월 300만원 이상').isPayInDoubt, isTrue);
      expect(listing('급여: 월 225만원 이상').isPayInDoubt, isFalse);
      expect(
        JobListing.of(const JobPosting(id: 1, jobCont: '급여: 월 300만원 이상'))
            .isPayInDoubt,
        isFalse,
        reason: 'there is no other to be wrong',
      );
    });
  });

  group('deadline', () {
    JobLabel closes(
      String day, {
      String title = '병동 간호사',
      String duties = '',
    }) => JobListing.of(
      JobPosting(
        id: 1,
        title: title,
        receiptCloseDt: day,
        jobCont: duties,
        postedAt: DateTime(2026, 12, 20),
      ),
    ).deadline;

    test('counts the days while they are few', () {
      expect(closes('20261222'), ('오늘 마감', JobLabelTone.urgent));
      expect(closes('20261223'), ('내일 마감', JobLabelTone.urgent));
      expect(closes('20261225'), ('3일 뒤 마감', JobLabelTone.urgent));
      expect(closes('20261231'), ('9일 뒤 마감', JobLabelTone.plain));
      expect(closes('20270131'), ('1월 31일 마감', JobLabelTone.plain));
      expect(closes('20261221'), ('마감된 공고', JobLabelTone.missing));
    });

    test('says how a posting without one ends', () {
      expect(closes('채용시까지'), ('채용 시 마감', JobLabelTone.plain));
      expect(closes('상시채용'), ('상시 채용', JobLabelTone.plain));
      expect(closes(''), ('마감일 미등록', JobLabelTone.missing));
    });

    test('is asked about where the posting names another', () {
      expect(closes('20261231', duties: '접수기간 : 12.1(화) ~ 12.26(토)까지'), (
        '마감일 확인 필요',
        JobLabelTone.unsure,
      ));
    });

    test('warns of a posting left up for years', () {
      const old = ('오래된 공고일 수 있어요', JobLabelTone.unsure);
      expect(closes('', title: '2024년 신규간호사 모집'), old);
      expect(closes('상시채용', title: '2022년 간호사 상시채용공고'), old);
      // Last spring's graduates, asked for in this year's words.
      expect(closes('', title: '2026년 신규간호사(졸업예정자) 모집'), old);
      expect(closes('', title: '2027년 신규간호사 모집').$1, '마감일 미등록');
    });
  });
}
