import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a quote', () {
    String quote(String text, String words) =>
        JobText.quote(text, words.allMatches(text).first);

    test('is the line, without its bullet', () {
      expect(
        quote('주요업무\n- 급여 : 월 300만원 이상\n- 4대보험', '300만원'),
        '급여 : 월 300만원 이상',
      );
      expect(quote('가. 접수기간 : ~12.16까지', '12.16'), '접수기간 : ~12.16까지');
      expect(quote('급여 : 월 300만원 이상', '급여'), '급여 : 월 300만원 이상');
    });

    test('is the clause of a long line, and shows what it leaves out', () {
      final line =
          '저희 병원은 가족 같은 분위기의 병원입니다. 경력 1년 이상. '
          '${'주차 가능하며 식사를 제공합니다. ' * 4}';
      expect(quote(line, '경력'), '경력 1년 이상…');
    });

    test('is cut where a line has no end', () {
      final line = '가나다라마바사' * 40;
      final match = '사'.allMatches(line, 140).first;
      final words = JobText.quote(line, match);
      expect(words, startsWith('…'));
      expect(words, endsWith('…'));
      expect(words.length, lessThanOrEqualTo(62));
    });

    test('never cuts an emoji in two', () {
      final line = '🏥' * 100;
      final match = '🏥'.allMatches(line).elementAt(50);
      final words = JobText.quote(line, match).replaceAll('…', '');
      expect(words.runes.every((rune) => rune == '🏥'.runes.single), isTrue);
    });
  });

  test('a line is cleaned of its bullet or number, but not of a date', () {
    for (final (line, clean) in [
      ('- 이력서', '이력서'),
      ('1. 병동 간호', '병동 간호'),
      ('(2) 3교대 근무 가능자', '3교대 근무 가능자'),
      ('12. 24시간 당직', '24시간 당직'),
      ('2. 1) 간호사 면허증', '간호사 면허증'),
      ('12. 31.(목) 18:00까지', '12. 31.(목) 18:00까지'),
      ('12. 24(목) ~ 12. 31(목)', '12. 24(목) ~ 12. 31(목)'),
      ('- 3. 1. 임용 예정', '3. 1. 임용 예정'),
      ('1) 12. 31.까지 우편 접수', '12. 31.까지 우편 접수'),
      // A form nobody filled in.
      ('1.\n2.\n3.', ''),
      ('1. 2. 3.', ''),
      ('1.\n2.\n3. 토익', '토익'),
    ]) {
      expect(JobText.clean(line), clean, reason: line);
    }
  });
}
