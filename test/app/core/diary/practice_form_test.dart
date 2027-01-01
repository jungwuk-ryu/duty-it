import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/practice_form.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1);

  DiaryPage page(
    String iso, {
    String place = '성인간호 · 72병동',
    String text = '활력징후 재기',
    String learned = '',
    String next = '',
    String? mood,
  }) => DiaryPage.blank(DiaryRole.student, dutyDate(iso)).edited({
    'place': place,
    'text': text,
    'learned': learned,
    'next': next,
    'mood': mood,
  }, now: now);

  List<String> daysOf(Iterable<DiaryPage>? pages) => [
    for (final page in pages ?? const <DiaryPage>[])
      AppUtils.formatIsoDate(page.day).substring(5),
  ];

  group('what it calls things', () {
    test('has names of its own until a school has others', () {
      const form = PracticeForm();
      expect(form.heading, '실습 일지');
      expect(FormCell.values.map(form.nameOf), [
        '날짜',
        '실습지',
        '오늘 한 일',
        '배운 것',
        '느낀 점',
      ]);
      expect(form.isRenamed, isFalse);
    });

    test('goes back to its own where somebody left nothing', () {
      final form = const PracticeForm()
          .titled('  ')
          .calling(FormCell.text, '실습 내용 ')
          .calling(FormCell.next, ' ');
      expect(form.heading, '실습 일지');
      expect(form.nameOf(FormCell.text), '실습 내용');
      expect(form.nameOf(FormCell.next), '느낀 점');
      expect(form.isRenamed, isTrue);
      // The same names written out are no others.
      expect(
        const PracticeForm().calling(FormCell.text, '오늘 한 일').isRenamed,
        isFalse,
      );
      // Whose it is is no name.
      expect(const PracticeForm().ownedBy('김가나').isRenamed, isFalse);
    });

    test('keeps whose it is when the names go back', () {
      final form = const PracticeForm()
          .titled('아동간호학 실습')
          .ownedBy('김가나')
          .calling(FormCell.text, '실습 내용');
      expect(form.unnamed, const PracticeForm(owner: '김가나'));
    });

    test('is read as it was written, and never fails to be', () {
      final form = const PracticeForm()
          .titled('아동간호학 실습')
          .ownedBy('2023 김가나')
          .calling(FormCell.learned, '학습 내용');
      expect(PracticeForm.fromValue(form.value), form);
      for (final value in [
        null,
        'text',
        <String, dynamic>{},
        <String, dynamic>{'title': 3, 'names': 'text'},
        <String, dynamic>{
          'names': <String, dynamic>{'text': 7, 'unknown': '가'},
        },
      ]) {
        expect(PracticeForm.fromValue(value), const PracticeForm());
      }
    });
  });

  group('what is handed in', () {
    Map<FormReach, List<String>> reaches(String iso, List<DiaryPage> all) => {
      for (final MapEntry(key: reach, value: pages) in PracticeForm.reachesFrom(
        all.firstWhere((page) => page.day == dutyDate(iso)),
        all,
      ).entries)
        reach: daysOf(pages),
    };

    test('is one page, its practice or its month, the first day first', () {
      final all = [
        page('2026-11-30', place: '아동간호 · 81병동'),
        page('2026-11-25'),
        page('2026-11-24'),
        page('2026-10-30'),
        page('2026-11-02'),
      ];
      expect(reaches('2026-11-24', all), {
        FormReach.page: ['11-24'],
        // Never mind that it began in the month before.
        FormReach.practice: ['11-24', '11-25'],
        FormReach.month: ['11-02', '11-24', '11-25', '11-30'],
      });
    });

    test('takes a practice for over after three weeks without it', () {
      final all = [
        page('2026-10-01'),
        page('2026-10-30'),
        page('2026-11-02'),
        // Written with other spaces, but the same one.
        page('2026-11-20', place: '성인간호·72 병동'),
      ];
      expect(reaches('2026-11-02', all)[FormReach.practice], [
        '10-30',
        '11-02',
        '11-20',
      ]);
      expect(reaches('2026-10-01', all).keys, [
        FormReach.page,
        FormReach.month,
      ]);
    });

    test('ends a practice where another one came in between', () {
      final all = [
        page('2026-11-02'),
        page('2026-11-03', place: '지역사회 · 보건소'),
        page('2026-11-04'),
        page('2026-11-05'),
      ];
      expect(reaches('2026-11-05', all)[FormReach.practice], [
        '11-04',
        '11-05',
      ]);
    });

    test('offers nothing twice', () {
      expect(reaches('2026-11-02', [page('2026-11-02')]).keys, [
        FormReach.page,
      ]);
      // The practice is all of the month.
      final all = [page('2026-11-02'), page('2026-11-03')];
      expect(reaches('2026-11-02', all).keys, [
        FormReach.page,
        FormReach.practice,
      ]);
      // Without a place there is only the month.
      final placeless = [
        page('2026-11-02', place: ''),
        page('2026-11-03', place: ''),
      ];
      expect(reaches('2026-11-02', placeless).keys, [
        FormReach.page,
        FormReach.month,
      ]);
    });

    test('leaves out pages without words', () {
      final all = [
        page('2026-11-02'),
        page('2026-11-03', place: '', text: '', mood: 'good'),
      ];
      expect(reaches('2026-11-02', all).keys, [FormReach.page]);
    });

    test('goes by the page at hand, not by one kept before it', () {
      final all = [page('2026-11-02', place: ''), page('2026-11-03')];
      final reach = PracticeForm.reachesFrom(
        page('2026-11-02', text: '새로 쓴 것'),
        all,
      );
      expect(daysOf(reach[FormReach.practice]), ['11-02', '11-03']);
      expect(
        reach[FormReach.practice]!.first.answerTo(DiaryQuestion.text),
        '새로 쓴 것',
      );
    });
  });

  group('the paper', () {
    test('has the words in the cells of the school, and only those', () {
      final paper = const PracticeForm()
          .titled('성인간호학 실습')
          .ownedBy(' 김가나 ')
          .calling(FormCell.text, '실습 내용')
          .filledWith([
            page('2026-11-25', learned: ' 방울 수 계산\n', mood: 'good'),
          ], isCovered: false);
      expect(paper.title, '성인간호학 실습');
      expect(paper.owner, '김가나');
      expect(
        [for (final row in paper.tables.single) (row.label, row.text)],
        [
          ('날짜', '2026년 11월 25일 (수)'),
          ('실습지', '성인간호 · 72병동'),
          ('실습 내용', '활력징후 재기'),
          ('배운 것', '방울 수 계산'),
          // To be filled in by hand.
          ('느낀 점', ''),
        ],
      );
      expect(paper.tables.single.map((row) => row.lines), [1, 1, 4, 4, 3]);
    });

    test('covers what could tell who a patient is', () {
      final pages = [
        page('2026-11-25', text: '702호 김가나 님 활력징후', learned: '이다라 님 드레싱'),
        page('2026-11-26', place: '간호관 502호'),
      ];
      final patients = PracticeForm.patientsIn(pages);
      expect(patients.words, ['702호', '김가나', '이다라']);
      expect(patients.summary, '병실 호수 1개 · 이름 2개');

      String text({required bool isCovered}) => [
        for (final table
            in const PracticeForm()
                .filledWith(pages, isCovered: isCovered)
                .tables)
          for (final row in table) row.text,
      ].join('|');
      expect(text(isCovered: true), contains('○○○호 김○○ 님 활력징후'));
      expect(text(isCovered: true), contains('이○○ 님 드레싱'));
      expect(text(isCovered: true), contains('간호관 502호'));
      expect(text(isCovered: false), contains('702호 김가나 님 활력징후'));
    });

    test('does not find a patient half in one answer and half in another', () {
      final pages = [page('2026-11-25', text: '오늘은 이다라', learned: '님은 존칭')];
      expect(PracticeForm.patientsIn(pages).isEmpty, isTrue);
    });
  });

  test('names the file by what it is and for which days', () {
    const form = PracticeForm();
    expect(form.fileNameFor([page('2026-11-25')]), '실습 일지 2026년 11월 25일');
    expect(
      form.fileNameFor([page('2026-11-20'), page('2026-11-25')]),
      '실습 일지 2026년 11월 20–25일',
    );
    expect(
      form.fileNameFor([page('2026-10-30'), page('2026-11-02')]),
      '실습 일지 2026년 10월 30일–11월 2일',
    );
    expect(
      form.titled('실습/일지: "아동"  간호').fileNameFor([page('2026-11-25')]),
      '실습 일지 아동 간호 2026년 11월 25일',
    );
    expect(
      form.titled('???').fileNameFor([page('2026-11-25')]),
      '실습 일지 2026년 11월 25일',
    );
  });
}
