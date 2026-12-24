import 'package:duty_it/app/core/utils/job_application.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('how to apply', () {
    JobApplication receipt(String text) => JobApplication.parse(receipt: text);

    test('puts the least trouble first', () {
      final apply = receipt('방문,우편,팩스,고용24,이메일');
      expect(apply.channels, ['고용24', '이메일', '팩스', '우편', '방문']);
      expect(apply.headline, '고용24에서 바로 지원할 수 있어요');
      expect(apply.how, isNull);
      expect(apply.takesFax, isTrue);
    });

    test('is read out of a sentence', () {
      final online = receipt('본원 채용 홈페이지 온라인 접수');
      expect(online.headline, '채용 홈페이지에서 지원해요');
      expect(online.how, isNull);

      final mail = receipt('이메일 접수: nurse@example.com');
      expect(mail.channels, ['이메일']);
      expect(mail.how, '이메일 접수: nurse@example.com');

      expect(receipt('방문 및 우편 접수').headline, '우편·방문으로 지원해요');
    });

    test('leaves out what is not accepted', () {
      final apply = receipt('온라인 접수(본원 채용 홈페이지); 이메일 및 우편접수 불가');
      expect(apply.channels, ['채용 홈페이지']);
      // In brackets it says nothing against what stands before them.
      expect(receipt('온라인 지원만 가능(우편 및 방문접수 불가)').channels, ['채용 홈페이지']);
    });

    test('is by mail when the homepage only has the form', () {
      expect(
        receipt('병원 홈페이지에서 지원서 양식을 내려받아 이메일(nurse@example.com) 접수').channels,
        ['이메일'],
      );
      expect(receipt('병원 홈페이지에서 지원서 다운로드 후 작성').channels, ['채용 홈페이지']);
    });

    test('goes by its English names too', () {
      final apply = receipt('방문, 우편, FAX 또는 E-Mail 접수');
      expect(apply.channels, ['이메일', '팩스', '우편', '방문']);
      expect(apply.how, isNull);
    });

    test('may be typed where a box was not ticked', () {
      expect(receipt('방문,기타(이메일(nurse@example.com) 접수)').channels, [
        '이메일',
        '방문',
      ]);
      // That is how to title it, and no other way.
      expect(receipt('방문,고용24,기타(고용24 이메일 지원시 제목에 성함 기재)').channels, [
        '고용24',
        '방문',
      ]);
    });

    test('is for the posting itself to tell when nothing is known', () {
      expect(JobApplication.parse().headline, '지원 방법은 원문에서 확인해 보세요');
    });

    test('keeps what was typed beside the boxes', () {
      final apply = receipt('방문,고용24,기타(* 채용 문의: 02-000-0000\r\n* 방문 전 연락)');
      expect(apply.channels, ['고용24', '방문']);
      expect(apply.how, '* 채용 문의: 02-000-0000\n* 방문 전 연락');
    });
  });

  group('the steps', () {
    List<String> steps(String text) =>
        JobApplication.parse(selection: text).steps;

    test('are read however they were typed', () {
      const expected = ['서류', '면접', '채용검진', '최종 합격'];
      expect(steps('서류전형 > 면접전형 > 채용검진 > 최종합격'), expected);
      expect(steps('1차 서류 심사 → 2차 면접 전형 → 3차 채용검진 → 최종 합격통보'), expected);
      expect(steps('서류전형, 면접전형, 채용검진(최종합격자 대상), 최종합격'), expected);
      expect(steps('서류,면접'), ['서류', '면접']);
      expect(steps('서류전형, 1차 면접전형, 2차 면접전형'), ['서류', '1차 면접', '2차 면접']);
    });

    test('are told apart by their numbers', () {
      const expected = ['서류', '면접'];
      expect(steps('1.서류전형 2.면접전형'), expected);
      expect(steps('1) 서류전형 2) 면접'), expected);
      expect(steps('(1) 서류전형 (2) 면접'), expected);
      expect(steps('①서류전형 ②면접전형'), expected);
      expect(steps('1차 서류전형 2차 면접전형'), expected);
      expect(steps('1차:서류전형 2차:면접전형'), expected);
      expect(steps('1차 - 서류전형, 2차 - 면접전형'), expected);
      expect(steps('1차(서류전형) 2차(면접전형)'), expected);
      expect(steps('1단계: 서류전형, 2단계: 면접전형'), expected);
      expect(steps('1. 서류전형 2. 면접전형 3. 최종합격'), [...expected, '최종 합격']);
      expect(steps('서류 1차면접 2차면접'), ['서류', '1차면접', '2차면접']);
      expect(steps('1차 서류전형 / 2차 면접전형'), expected);
      expect(steps('1. 서류전형(5배수) 후 2. 면접전형'), expected);
      expect(steps('1차(서류전형(5배수)), 2차(면접전형)'), expected);
      expect(steps('서류전형, 1,2차 면접'), ['서류', '1·2차 면접']);
      expect(steps('서류전형, 2차 면접, 3차 신체검사'), ['서류', '면접', '신체검사']);
    });

    test('follow one after another', () {
      const expected = ['서류', '면접'];
      expect(steps('서류전형 후 면접'), expected);
      expect(steps('서류심사 후 면접심사'), expected);
      expect(steps('서류전형 후, 면접전형'), expected);
      expect(steps('1차 서류전형 후 2차 면접'), expected);
      expect(steps('서류 후 면접 후 최종합격'), [...expected, '최종 합격']);
      // Neither of these goes on to another step.
      expect(steps('서류심사 후 개별연락'), ['서류 후 개별연락']);
      expect(steps('면접 후 채용'), ['면접 후 채용']);
    });

    test('are the posting\'s own words where their numbers make no sense', () {
      for (final text in [
        '1.서류전형 3.면접전형',
        '서류전형 1. 5. 면접전형 1. 9. 발표',
        '1차 서류전형 합격자에 한해 2차 면접',
      ]) {
        final apply = JobApplication.parse(selection: text);
        expect(apply.steps, isEmpty, reason: text);
        expect(apply.stepsText, text);
      }
    });

    test('have the exam that only the brackets tell of', () {
      const expected = ['서류', '면접', '신체검사', '최종 합격'];
      expect(steps('서류전형, 면접전형(면접 후 신체검사 실시), 최종합격'), expected);
      expect(steps('서류전형 → 면접전형 → 최종합격(신체검사)'), expected);
      expect(steps('서류전형, 면접전형(합격자 신체검사), 신체검사, 최종합격'), expected);
      expect(steps('서류전형 - 면접전형(합격자 신체검사) - 신체검사 - 최종합격'), expected);
      expect(steps('서류전형, 면접전형, 최종합격자 신체검사'), ['서류', '면접', '신체검사']);
    });

    test('are told from what is said about them', () {
      final apply = JobApplication.parse(
        selection: '서류전형 후 면접전형; 서류전형은 채용 시까지, 합격자 개별 발표',
      );
      expect(apply.steps, ['서류', '면접']);
      expect(apply.stepsText, contains('서류전형은 채용 시까지'));
    });

    test('keep the text when it says more', () {
      final apply = JobApplication.parse(
        selection: '면접전형(2026.12.28. 예정), 채용신체검사',
      );
      expect(apply.steps, ['면접', '채용신체검사']);
      expect(apply.stepsText, '면접전형(2026.12.28. 예정), 채용신체검사');

      final dated = JobApplication.parse(
        selection: '서류전형 → 면접 → 최종합격. 서류 합격자 발표 2027.01.15, 면접 2027년 1월 중',
      );
      expect(dated.steps, ['서류', '면접', '최종 합격']);
      expect(dated.stepsText, contains('면접 2027년 1월 중'));

      final prose = JobApplication.parse(
        selection: '1차(서류전형): 모집인원의 5배수\r\n2차(면접전형): 1배수',
      );
      expect(prose.steps, isEmpty);
      expect(prose.stepsText, '1차(서류전형): 모집인원의 5배수\n2차(면접전형): 1배수');
    });
  });

  group('the documents', () {
    test('are a list', () {
      final apply = JobApplication.parse(
        documents: '이력서,자사이력서양식,기타(간호사 면허증\r\n자격증 사본(해당자))',
      );
      expect(apply.documents, ['이력서', '회사 이력서 양식', '간호사 면허증', '자격증 사본(해당자)']);
      expect(apply.documentsText, isNull);
    });

    test('stay a sentence when they are one', () {
      final apply = JobApplication.parse(documents: '증빙서류는 최종합격자에 한하여 추후 제출');
      expect(apply.documents, isEmpty);
      expect(apply.documentsText, '증빙서류는 최종합격자에 한하여 추후 제출');
    });
  });
}
