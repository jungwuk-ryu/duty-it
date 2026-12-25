import 'package:duty_it/app/core/utils/job_duties.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the department', () {
    test('comes first in postings from hospitals\' own pages', () {
      final duties = JobDuties.parse(
        '근무지: 분만실; NICU\n산모와 신생아 간호',
        title: '간호사 모집',
        startsWithDepartment: true,
      )!;
      expect(duties.department, '분만실, NICU');
      expect(duties.lines, const [JobLine(JobLineKind.plain, '산모와 신생아 간호')]);
    });

    test('is not where the hospital is, which has a place of its own', () {
      String? department(String workplace) => JobDuties.parse(
        '근무지: $workplace\n업무',
        startsWithDepartment: true,
      )!.department;
      expect(department('듀잇도 듀잇시 듀잇로110 듀잇병원; 간호본부 외래간호팀'), '간호본부 외래간호팀');
      expect(department('듀잇병원 진료협력팀 (듀잇시 듀잇구 듀잇로 1)'), '듀잇병원 진료협력팀');
      expect(department('듀잇시 듀잇구, 병동'), '병동');
      expect(department('듀잇시 듀잇구'), isNull);
      expect(department('듀잇병원'), isNull);
    });

    test('is short, with the rest left to read', () {
      final long = JobDuties.parse(
        '근무지: 외래(주사실, 심혈관촬영실, 내시경실), 특수부서(인공신장실, 수술실, 응급실, 중환자실)',
        startsWithDepartment: true,
      )!;
      expect(long.department, '외래, 특수부서');
      expect(long.lines.single.label, '근무지');

      final none = JobDuties.parse(
        '근무지: 인력 운영에 따라 다른 부서에서도 근무 가능',
        title: '신규간호사 채용',
        startsWithDepartment: true,
      )!;
      expect(none.department, isNull);
      expect(none.lines.single.text, '인력 운영에 따라 다른 부서에서도 근무 가능');
    });

    test('is what the title names elsewhere', () {
      String? department(String title) =>
          JobDuties.parse('', title: title)?.department;
      expect(department('병동 간호사 모집'), '병동');
      expect(department('외래 및 주사실 간호사 채용'), '외래·주사실');
      // One ward, named twice.
      expect(department('병동 간호사(간호간병통합병동)'), '간호간병통합병동');
      expect(department('일반병동, 재활병동 3교대 간호사'), '일반병동·재활병동');
      expect(department('산후조리원 간호사 모집'), '산후조리원');
      expect(department('3교대병동 간호사 모집'), '병동');
      expect(department('간호사, 조리사, 병동도우미 채용'), isNull);
      expect(department('병동/수술실/외래/응급실 간호사'), isNull);
      expect(department('간호사 모집'), isNull);
    });
  });

  group('the description', () {
    List<String> lines(String text) => [
      for (final line in JobDuties.parse(text)!.lines) '$line',
    ];

    test('keeps the headings and lists the employer typed', () {
      expect(
        lines(
          '[업무 내용]\r\n'
          '- 투약 및 처치\r\n'
          'ㆍ환자 상태 관찰\r\n'
          '■ 근무 조건\r\n'
          '1. 근무형태 : 3교대\r\n'
          '성실히 근무할 분을 찾습니다.',
        ),
        [
          'heading(업무 내용)',
          'item(투약 및 처치)',
          'item(환자 상태 관찰)',
          'heading(근무 조건)',
          'plain(근무형태 | 3교대)',
          'plain(성실히 근무할 분을 찾습니다.)',
        ],
      );
    });

    test('drops rows of dashes and stars', () {
      expect(lines('병동 간호\n----------\n★★★'), ['plain(병동 간호)']);
    });

    test('does not take a sentence for a heading', () {
      expect(lines('1. 함께 일할 간호사 선생님을 찾습니다.'), [
        'item(1 | 함께 일할 간호사 선생님을 찾습니다.)',
      ]);
    });
  });

  test('a date at the start of a line keeps its month', () {
    String line(String text) => '${JobDuties.parse(text)!.lines.single}';
    expect(line('12. 31.(목) 서류 마감'), 'plain(12. 31.(목) 서류 마감)');
    expect(line('12. 24(목) 면접'), 'plain(12. 24(목) 면접)');
    expect(line('12. 24시간 당직'), 'heading(24시간 당직)');
    // Which of these is the list's number cannot be told, so all stay.
    expect(line('1. 12. 31.까지 접수'), 'plain(1. 12. 31.까지 접수)');
  });

  test('nothing is read from nothing', () {
    expect(JobDuties.parse(' \r\n- '), isNull);
  });
}
