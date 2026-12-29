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
    finds('702호김가나님', '병실 호수 1개 · 이름 1개', '○○○호김○○님');
    finds('여가나 할머니', '이름 1개', '여○○ 할머니');
    finds('남궁가나 님', '이름 1개', '남○○○ 님');
    finds('김가나 산모, 이다라 대상자', '이름 2개', '김○○ 산모, 이○○ 대상자');
  });

  test('takes a name for one by the age behind it, too', () {
    finds('김가나(82세)', '이름 1개', '김○○(82세)');
    finds('김가나 F/82', '이름 1개', '김○○ F/82');
    finds('이다라, 45세, 남', '이름 1개', '이○○, 45세, 남');
    for (final text in ['여자 82세', '환자 45/M', '우리 3세대']) {
      leaves(text);
    }
  });

  test('tells what it found, each once and as it stands in the text', () {
    final words = PatientWords.of('김가나 님은 702호, 김가나 님 옆은 이다라 님');
    expect(words.words, ['김가나', '702호', '이다라']);
    expect(words.summary, '병실 호수 1개 · 이름 3개');
    expect(PatientWords.of('오늘은 조용했다').words, isEmpty);
  });

  test('finds numbers that belong to one person only', () {
    finds('901231-1234567', '주민번호 1개', '○○○○○○-○○○○○○○');
    finds('등록 12345678', '등록번호 1개', '등록 ○○○○○○○○');
    finds('82년생 폐렴', '생년월일 1개', '○○년생 폐렴');
    finds('생년월일 1982.03.04', '생년월일 1개', '생년월일 ○○○○.○○.○○');
  });

  test('leaves sums, doses and the numbers of laws alone', () {
    for (final text in [
      '월급 3000000원이면 세후 얼마야?',
      '연봉 45000000 원',
      '페니실린 5000000 단위',
      '헤파린 1000000IU',
      '간호사 500000명 시대',
      '고시 제2026-123호',
      '시행규칙 제 1023호',
    ]) {
      leaves(text);
    }
    // What stands behind the number of a patient is no measure of it.
    for (final text in [
      '12345678 원무과에 전화',
      '12345678 F/82',
      '12345678번 검사 결과',
      '12345678 만 82세',
    ]) {
      expect(PatientWords.of(text).counts, {PatientClue.recordNumber: 1});
    }
  });

  test('knows a text that was covered', () {
    for (final text in [
      ...['702호 김가나 님', '이순 할머니 약', '1203 호', '김가나(82세)', '남궁가나 님'],
      ...['901231-1234567', '등록 12345678', '82년생 폐렴', '생년월일 1982.03.04'],
    ]) {
      final covered = PatientWords.of(text).covered;
      expect(PatientWords.isCovered(text), isFalse, reason: text);
      expect(PatientWords.isCovered(covered), isTrue, reason: covered);
    }
    for (final text in ['국시 ○× 퀴즈 내줘', '퀴즈○×', '○, × 중에', '서울○○병원 면접']) {
      expect(PatientWords.isCovered(text), isFalse, reason: text);
    }
  });

  test('leaves what patients have and who works there alone', () {
    for (final text in [
      ...'신장 유방암 위암 류마티스 천식 정신과 신부전 백혈병 조현병 전립선 장루'.split(' '),
      ...'배액관 수술 안정 임산부 소아 치매 당뇨 골절 고령의 임신한 고마운'.split(' '),
    ]) {
      leaves('$text 환자');
      leaves('$text 환자분께 설명');
    }
    leaves('박선생님께 인계를 들었다');
    leaves('이교수님 회진');
    leaves('조원님들과 함께');
    leaves('유치원생 환아');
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
