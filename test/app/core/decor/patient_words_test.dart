import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void finds(String text, String summary, String covered) {
    final words = PatientWords.of(text);
    expect(words.summary, summary, reason: text);
    expect(words.covered, covered, reason: text);
    expect(words.isEmpty, isFalse);
    // Once is enough.
    expect(PatientWords.of(covered).isEmpty, isTrue, reason: covered);
  }

  void leaves(String text) {
    final words = PatientWords.of(text);
    expect(words.summary, isEmpty, reason: text);
    expect(words.covered, text);
  }

  test('finds the room and the name of a patient', () {
    finds('702호 김철수 님 퇴원 준비', '병실 호수 1개 · 이름 1개', '○○○호 김○○ 님 퇴원 준비');
    finds('박영희환자', '이름 1개', '박○○환자');
    finds('이순 할머니 약', '이름 1개', '이○ 할머니 약');
    finds('1203호', '병실 호수 1개', '○○○○호');
  });

  test('finds numbers that belong to one person only', () {
    finds('901231-1234567', '주민번호 1개', '○○○○○○-○○○○○○○');
    finds('등록 12345678', '등록번호 1개', '등록 ○○○○○○○○');
    finds('82년생 폐렴', '생년월일 1개', '○○년생 폐렴');
    finds('생년월일 1982.03.04', '생년월일 1개', '생년월일 ○○○○.○○.○○');
  });

  test('leaves the words of the ward alone', () {
    for (final text in [
      '선생님 생신',
      '수간호사 선생님',
      '전동 환자 많음',
      '우리 환자',
      '신환 3명',
      '엄마 환갑',
      '고객님',
      '12월 근무',
      '강릉 여행',
      '3호선 타기',
      '10일 14일 근무',
      '날씨 좋은 날',
      '',
    ]) {
      leaves(text);
    }
  });
}
