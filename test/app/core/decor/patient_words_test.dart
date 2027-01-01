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
    finds('김서연 산모, 박지우 대상자', '이름 2개', '김○○ 산모, 박○○ 대상자');
  });

  test('takes a name for one by the age behind it, too', () {
    finds('김서연(82세)', '이름 1개', '김○○(82세)');
    finds('박지우 F/82', '이름 1개', '박○○ F/82');
    // Even rare ones, where nothing else could stand.
    finds('김가나 F/82', '이름 1개', '김○○ F/82');
    finds('이다라(82세)', '이름 1개', '이○○(82세)');
    finds('최유나, 45세, 남', '이름 1개', '최○○, 45세, 남');
    finds('702호 김말순 82세 폐렴', '병실 호수 1개 · 이름 1개', '○○○호 김○○ 82세 폐렴');
    finds('강춘자 만 82세', '이름 1개', '강○○ 만 82세');
    for (final text in ['여자 82세', '환자 45/M', '우리 3세대']) {
      leaves(text);
    }
  });

  test('takes a name for one after the word for a patient', () {
    finds('환자 김서연 퇴원', '이름 1개', '환자 김○○ 퇴원');
    finds('환자 이름은 박지우', '이름 1개', '환자 이름은 박○○');
    finds('환자명: 최유나', '이름 1개', '환자명: 최○○');
    leaves('환자 이동은 천천히');
    leaves('환자 안정이 먼저');
  });

  test('takes the name for one wherever it stands, once it is known', () {
    finds('김서연 환자 낙상. 김서연이 혼자 걸었다', '이름 2개', '김○○ 환자 낙상. 김○○이 혼자 걸었다');
    finds('밤새 이다라가 울어서 이다라 님께', '이름 2개', '밤새 이○○가 울어서 이○○ 님께');
    // Too short to tell it from the start of another word.
    finds('이순 할머니, 이순간', '이름 1개', '이○ 할머니, 이순간');
  });

  test('knows the names of the old and of the young', () {
    for (final name in [
      ...'김영자 이정숙 박순자 최옥순 정말순 강복례 조춘희 윤금자 장점순 임분순'.split(' '),
      ...'한영수 오병철 서춘식 신길수 권판석 황덕수 안종철 송태호 류상규 홍만수'.split(' '),
      ...'문지훈 양현우 손민수 배은정 허미경 유혜진 남지영 심성민 노정훈 하은주'.split(' '),
      ...'곽서준 성도윤 차시우 주하준 우서윤 구지유 민하린 진다온 나예은 엄이안'.split(' '),
      '남궁민수',
      '황보영자',
    ]) {
      for (final text in ['$name 환자', '$name 82세', '환자 $name', '$name님']) {
        expect(PatientWords.of(text).words, [name], reason: text);
      }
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
    finds('82년 3월 4일생 폐렴', '생년월일 1개', '○○년 ○월 ○일생 폐렴');
    finds('생년월일 1982.03.04', '생년월일 1개', '생년월일 ○○○○.○○.○○');
    finds('생년월일: 1982년 3월 4일', '생년월일 1개', '생년월일: ○○○○년 ○월 ○일');
    // Which is no more than how old somebody is.
    leaves('82년생 폐렴');
    leaves('96년생인데 신규로 지원할 수 있어?');
  });

  test('leaves sums, doses and the numbers of laws alone', () {
    for (final text in [
      '월급 3000000원이면 세후 얼마야?',
      '연봉 45000000 원',
      '연봉 45000000 이상인 곳',
      '세후 2850400이면 적은 편이야?',
      '기본급은 1985200 정도',
      '보증금 5000000에 월세 550000',
      '공고 번호 123456 찾아줘',
      '공고 2026-123호',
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

  test('leaves days and other rooms alone', () {
    for (final text in [
      '260102 나이트 다음 오프',
      '20270113 마감 공고',
      '세미나실 301호 어디야?',
      '301호 강의실',
      '2027 호주 간호사',
      '300 호출',
    ]) {
      leaves(text);
    }
  });

  test('knows a text that was covered', () {
    for (final text in [
      ...['702호 김가나 님', '이순 할머니 약', '1203 호', '김서연(82세)', '남궁가나 님'],
      ...['901231-1234567', '등록 12345678', '82년 3월 4일생', '생년월일 1982.03.04'],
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

  // Whoever asks the assistant would not get the answer they are looking for.
  test('leaves what nurses ask alone', () {
    for (final text in [
      ...['정년 60세 이상인 병원', '정년이 60세인 곳', '정년은 65세야?', '정년(60세) 이후 촉탁'],
      ...['나이가 45세인데 신규로 갈 수 있어?', '나이 45세', '저 나이도 40세인데', '이직은 40세 전에'],
      ...['최소 20세', '남성은 40세까지', '성인은 19세부터', '노인은 65세부터', '공무원 60세'],
      ...['지원자 35세', '지원은 45세까지', '채용은 45세 미만', '임신은 35세', '전문대 30세'],
      ...['교육비 지원 대상자', '장학금 대상자', '신청 대상자', '임용 대상자', '이수 대상자', '채용 대상자'],
      ...['보수교육 유예 대상자', '정규직 전환 대상자', '전환형 대상자', '이수자 대상자', '이용자 65세 이상'],
      ...['지원자님', '신청자님', '구매자님', '연구원님', '위원님', '전문가님', '국장님', '조상님'],
      ...['이용 어르신', '마을 어르신', '주민 어르신', '노인정 할아버지', '이 병원 환자'],
    ]) {
      leaves(text);
    }
  });

  test('leaves what stands before a patient in a sentence alone', () {
    for (final text in [
      ...['65세 이상인 환자', '18세 이하인 환자', '어느 정도의 환자', '이정도 환자면', '방문한 환자'],
      ...['지시한 환자', '유일한 환자', '신기한 환자', '공복인 환자', '상태가 안정인 환자', '심해진 환자'],
      ...['주사기를 이용해 환자에게', '기구로 고정해 환자를', '안해서 환자가', '하지만 환자가'],
      ...['성향이 환자마다 달라', '안정은 환자에게', '신경은 환자마다', '이동이 어려운 환자'],
      ...['정신병 환자', '심장병 환자', '성인병 환자', '심정지 환자', '노숙인 환자', '이주민 환자'],
      ...['정상식 환자', '유동식 환자', '성인기 대상자', '임종기 대상자', '노인성 환자', '이유식 아기'],
      ...['조산아 아기', '조리원 산모', '정상인 환자', '현지인 환자', '정치인 환자', '유소아 환자'],
    ]) {
      leaves(text);
    }
  });
}
