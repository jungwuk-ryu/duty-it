import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/practice_form.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/practice_form_sheet.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_phone_lock.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/pdf_text.dart';
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DiaryDay at(String iso) => (role: DiaryRole.student, day: dutyDate(iso));

  /// Three days of one practice, and the first of another one.
  Future<void> open(
    WidgetTester tester, {
    String iso = '2026-11-25',
    bool isPage = false,
    void Function()? before,
    double textScale = 1,
    Size size = const Size(390, 1500),
    FakePhoneLock? phone,
  }) async {
    duty = await DutySpaceFixture.open(
      now: '2026-12-10 12:00',
      ids: '',
      diary: MemoryPictures(),
      phoneLock: phone,
    );
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
    duty.diary
      ..edit(at('2026-11-23'), {'place': '성인간호 · 72병동', 'text': '물품 자리 익히기'})
      ..edit(at('2026-11-24'), {'text': '활력징후 재기'})
      ..edit(at('2026-11-25'), {
        'text': '낙상 위험 사정',
        'learned': '침대 난간부터',
        'mood': 'proud',
      })
      ..edit(at('2026-11-30'), {'place': '아동간호 · 81병동', 'text': '놀이 간호'});
    before?.call();
    await pumpDutyPage(
      tester,
      const Scaffold(body: DutyCalendarView()),
      size: size,
      textScale: textScale,
    );
    final context = tester.element(find.byType(DutyCalendarView));
    unawaited(
      isPage
          ? DiaryPageSheet.show(context, at(iso))
          : PracticeFormSheet.show(context, dutyDate(iso)),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (it) => it is Semantics && it.properties.label == label,
    ),
    matching: find.byType(EditableText),
  );

  /// Sends the form as a file, which takes real time.
  Future<void> send(WidgetTester tester, String button) async {
    await tester.runAsync(() async {
      await tester.tap(find.text(button));
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        final button = tester.widget<TextButton>(
          find.ancestor(
            of: find.text('한글 파일'),
            matching: find.byType(TextButton),
          ),
        );
        if (button.onPressed != null) break;
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('shows the words of the page in the cells of the form', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('학교 양식으로 내보내기'), findsOneWidget);
    expect(find.text('2026년 11월 25일 (수)'), findsNothing);
    expect(findText('2026년 11월 25일 (수)'), findsOneWidget);
    expect(findText('성인간호 · 72병동'), findsWidgets);
    expect(findText('낙상 위험 사정'), findsOneWidget);
    expect(findText('침대 난간부터'), findsOneWidget);
    // Nothing was written there.
    expect(find.text('빈칸'), findsOneWidget);
    expect(find.text('학번 · 이름 적기'), findsOneWidget);
    // There is nobody to cover.
    expect(find.text('환자 정보 가리기'), findsNothing);
    expect(find.text('처음대로'), findsNothing);
  });

  testWidgets('hands in one page, the practice or the month', (tester) async {
    await open(tester);
    await tester.tap(find.text('이 실습지 3장'));
    await tester.pumpAndSettle();
    // The first sheet is the first day.
    expect(findText('2026년 11월 23일 (월)'), findsOneWidget);
    expect(findText('11월 23–25일을 날짜순으로 담아요'), findsOneWidget);

    await tester.tap(find.text('11월 4장'));
    await tester.pumpAndSettle();
    expect(findText('11월 23–25, 30일을 날짜순으로 담아요'), findsOneWidget);

    await tester.tap(find.text('이 장만'));
    await tester.pumpAndSettle();
    expect(findText('2026년 11월 25일 (수)'), findsOneWidget);
    expect(findTextContaining('날짜순으로'), findsNothing);
  });

  testWidgets('offers no choice where there is one page', (tester) async {
    await open(
      tester,
      before: () {
        for (final iso in ['2026-11-23', '2026-11-24', '2026-11-30']) {
          duty.diary.remove(at(iso));
        }
      },
    );
    expect(find.bySubtype<AppSegmentedControl<FormReach>>(), findsNothing);
    expect(findText('낙상 위험 사정'), findsOneWidget);
  });

  testWidgets('takes the names of the school, and keeps them', (tester) async {
    await open(tester);
    await tester.enterText(field('제목'), '성인간호학실습 일지');
    await tester.enterText(field('학번과 이름'), '2023 김가나');
    await tester.enterText(field('오늘 한 일 칸 이름'), '실습 내용');
    await tester.pump();
    final form = duty.diary.form.value;
    expect(form.heading, '성인간호학실습 일지');
    expect(form.owner, '2023 김가나');
    expect(form.nameOf(FormCell.text), '실습 내용');

    // One that is taken away is back to what it was, while the field is open
    // for another one.
    await tester.enterText(field('오늘 한 일 칸 이름'), '');
    await tester.pump();
    expect(duty.diary.form.value.nameOf(FormCell.text), '오늘 한 일');
    expect(
      tester.widget<EditableText>(field('오늘 한 일 칸 이름')).controller.text,
      '',
    );

    await tester.tap(find.text('처음대로'));
    await tester.pumpAndSettle();
    expect(duty.diary.form.value, const PracticeForm(owner: '2023 김가나'));
    expect(find.text('실습 일지'), findsWidgets);
    expect(
      tester.widget<EditableText>(field('오늘 한 일 칸 이름')).controller.text,
      '오늘 한 일',
    );
    expect(find.text('2023 김가나'), findsOneWidget);
    expect(find.text('처음대로'), findsNothing);
  });

  testWidgets('covers patients unless somebody wants them in it', (
    tester,
  ) async {
    await open(
      tester,
      before: () => duty.diary
        ..edit(at('2026-11-25'), {'text': '702호 김가나 님 낙상 위험 사정'})
        ..edit(at('2026-11-24'), {'text': '이다라 님, 최나라 님 드레싱'}),
    );
    expect(find.text('환자 정보 가리기'), findsOneWidget);
    expect(findText('‘702호’, ‘김가나’ 대신 ○로 적어요'), findsOneWidget);
    expect(findText('○○○호 김○○ 님 낙상 위험 사정'), findsOneWidget);

    await tester.tap(find.text('환자 정보 가리기'));
    await tester.pumpAndSettle();
    expect(findText('‘702호’, ‘김가나’ 그대로 담아요'), findsOneWidget);
    expect(findText('702호 김가나 님 낙상 위험 사정'), findsOneWidget);

    // Those of the other days count, too.
    await tester.tap(find.text('이 실습지 3장'));
    await tester.pumpAndSettle();
    expect(findText('‘이다라’, ‘최나라’, ‘702호’, 그 밖에 1개 그대로 담아요'), findsOneWidget);
  });

  testWidgets('sends a PDF with what the paper shows', (tester) async {
    final phone = SharingPhone(tester);
    await open(
      tester,
      before: () =>
          duty.diary.edit(at('2026-11-25'), {'next': '김가나 님께 먼저 인사하기'}),
    );
    await tester.enterText(field('학번과 이름'), '2023 이다라');
    await send(tester, 'PDF로 내보내기');

    final file = phone.files.single;
    expect(file.name, '실습 일지 2026년 11월 25일.pdf');
    expect(file.subject, '실습 일지 2026년 11월 25일');
    expect(file.type, 'application/pdf');
    final pdf = PdfText(file.content);
    expect(pdf.title, '실습 일지');
    expect(pdf.textOf(0), contains('2023 이다라'));
    expect(pdf.textOf(0), contains('김○○ 님께 먼저 인사하기'));
    expect(pdf.textOf(0), isNot(contains('김가나')));
    // Nothing is left lying on the phone.
    expect(File(file.path).parent.existsSync(), isFalse);
    // The sheet stays for whoever wants the other kind, too.
    expect(find.byType(PracticeFormSheet), findsOneWidget);
  });

  testWidgets('sends a Hangul file with all the days', (tester) async {
    final phone = SharingPhone(tester);
    await open(tester);
    await tester.tap(find.text('이 실습지 3장'));
    await tester.pumpAndSettle();
    await send(tester, '한글 파일');

    final file = phone.files.single;
    expect(file.name, '실습 일지 2026년 11월 23–25일.hwpx');
    expect(file.type, 'application/hwp+zip');
    final section = utf8.decode(
      ZipDecoder()
          .decodeBytes(file.content)
          .findFile('Contents/section0.xml')!
          .content,
    );
    for (final text in ['물품 자리 익히기', '활력징후 재기', '낙상 위험 사정']) {
      expect(section, contains(text));
    }
    expect(section, isNot(contains('놀이 간호')));
  });

  testWidgets('is shut while the diary is locked', (tester) async {
    final phone = FakePhoneLock();
    await open(tester, phone: phone);
    expect(find.byType(LockedPages), findsWidgets);
    expect(findText('낙상 위험 사정'), findsNothing);
    expect(find.text('한글 파일'), findsNothing);

    await tester.tap(find.byType(AppNormalButton).last);
    await tester.pumpAndSettle();
    expect(findText('낙상 위험 사정'), findsOneWidget);
  });

  testWidgets('is one tap away from a page with words on it', (tester) async {
    await open(tester, isPage: true);
    await tester.tap(find.text('학교 양식'));
    await tester.pumpAndSettle();
    expect(find.byType(PracticeFormSheet), findsOneWidget);
    expect(findText('낙상 위험 사정'), findsWidgets);
  });

  testWidgets('is not offered for a page without any', (tester) async {
    await open(tester, isPage: true, iso: '2026-12-10');
    expect(find.text('학교 양식'), findsNothing);
    expect(find.text('닫기'), findsOneWidget);
  });

  testWidgets('says where a long answer goes on', (tester) async {
    await open(
      tester,
      before: () =>
          duty.diary.edit(at('2026-11-25'), {'text': '활력징후를 재고 적었다. ' * 30}),
    );
    expect(findText('파일에는 끝까지 담겨요'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    testWidgets('fits a phone of ${size.width} with large text', (
      tester,
    ) async {
      await open(tester, size: size, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('PDF로 내보내기'), findsOneWidget);
    });
  }
}
