import 'dart:async';

import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/paper_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/photo_line.dart';
import 'package:duty_it/app/modules/diary/controllers/diary_photo_controller.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/photo_print.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/photo_table.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;
  late MemoryPictures photos;
  late FakePicker picker;
  late FakeFinder finder;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DiaryDay at(String iso, [DiaryRole role = DiaryRole.nurse]) =>
      (role: role, day: dutyDate(iso));

  /// The page of a day: the 1st is off, then come two days, two evenings, a day
  /// off, three nights and two days off.
  Future<void> open(
    WidgetTester tester,
    DiaryDay day, {
    void Function()? before,
    double textScale = 1,
    PlusLine? plus,
  }) async {
    photos = MemoryPictures();
    finder = FakeFinder();
    await tester.runAsync(() async {
      duty = await DutySpaceFixture.open(
        now: '2026-12-10 12:00',
        ids: day.role == DiaryRole.nurse ? 'O D D E E O N N N O O D' : '',
        diary: photos,
        pictures: plus == null ? null : MemoryPictures(),
        plus: plus,
      );
      picker = FakePicker(const [1, 1, 1])..file = await PhotoTable.photo();
    });
    duty.store.saveSettings(
      DutySpaceSettings(
        role: switch (day.role) {
          DiaryRole.nurse => DutyRole.nurse,
          DiaryRole.student => DutyRole.student,
        },
      ),
    );
    Get.put(DiaryPhotoController(picker: picker, finder: finder));
    before?.call();
    await pumpDutyPage(
      tester,
      const Scaffold(body: DutyCalendarView()),
      size: const Size(390, 1500),
      textScale: textScale,
      routes: [
        GetPage<void>(
          name: Routes.OWN_ITEM,
          page: () => TextButton(
            onPressed: () {
              (Get.arguments as OwnItemVisit).made =
                  duty.decor.decor.own.keys.firstOrNull;
              Get.back<void>();
            },
            child: const Text('스티커 만들기 화면'),
          ),
        ),
      ],
    );
    unawaited(
      DiaryPageSheet.show(tester.element(find.byType(DutyCalendarView)), day),
    );
    await tester.pumpAndSettle();
  }

  Finder onPaper(Finder finder) =>
      find.descendant(of: find.byType(DiaryPaper), matching: finder);
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (it) => it is Semantics && it.properties.label == label,
    ),
    matching: find.byType(EditableText),
  );
  Finder paper(PlainPaper paper) =>
      find.byWidgetPredicate((it) => it is PaperCell && it.name == paper.label);
  Finder item(String name) =>
      find.byWidgetPredicate((it) => it is TrayCell && it.label == name);

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('keeps a page as it is written', (tester) async {
    await open(tester, at('2026-12-09'));
    expect(find.text('근무 일지'), findsOneWidget);
    expect(onPaper(find.text('12월 9일 수 · 나이트')), findsOneWidget);
    expect(onPaper(find.text('23:00–07:00')), findsOneWidget);
    expect(onPaper(find.text('쓰기 시작한 시각이 남아요')), findsOneWidget);
    expect(find.text('닫기'), findsOneWidget);
    expect(find.text('이 장 지우기'), findsNothing);
    expect(duty.diary.pages.value, isEmpty);

    await tester.enterText(field('오늘을 한 줄로'), '사흘 나이트 끝.');
    await tester.enterText(field('배운 것 · 다시 볼 것'), '물부터 마시기');
    await tester.pumpAndSettle();
    final page = duty.diary.find(at('2026-12-09'))!;
    expect(page.answerTo(DiaryQuestion.text), '사흘 나이트 끝.');
    expect(page.answerTo(DiaryQuestion.learned), '물부터 마시기');
    expect(onPaper(find.text('처음 쓴 시각 12월 10일 12:00')), findsOneWidget);
    expect(find.text('다 썼어요'), findsOneWidget);
    // No school wants to see it.
    expect(find.text('학교 양식'), findsNothing);

    await tap(tester, find.text('다 썼어요'));
    expect(find.byType(DiaryPageSheet), findsNothing);
  });

  testWidgets('tells only what the roster really knows', (tester) async {
    await open(
      tester,
      at('2026-12-05'),
      before: () => duty.store
        ..setOvertime(dutyDate('2026-12-05'), 55)
        ..setMealSkipped(dutyDate('2026-12-05'), true),
    );
    expect(onPaper(find.text('초과 55분')), findsOneWidget);
    expect(onPaper(find.text('식사 못 함')), findsOneWidget);

    // Nobody noted when the day before ended.
    await tap(tester, find.byTooltip('앞 장, 12월 4일'));
    expect(onPaper(find.text('15:00–23:00')), findsOneWidget);
    expect(onPaper(find.textContaining('퇴근')), findsNothing);
    expect(onPaper(find.textContaining('식사')), findsNothing);
  });

  testWidgets('takes a face, and takes it back', (tester) async {
    await open(tester, at('2026-12-09'));
    await tap(tester, find.text('지쳤어'));
    expect(duty.diary.find(at('2026-12-09'))!.mood, DiaryMood.tired);
    await tap(tester, find.text('뿌듯해'));
    expect(duty.diary.find(at('2026-12-09'))!.mood, DiaryMood.proud);
    await tap(tester, find.text('뿌듯해'));
    // An empty page is none.
    expect(duty.diary.find(at('2026-12-09')), isNull);
  });

  testWidgets('leafs through the duties that are over', (tester) async {
    await open(
      tester,
      at('2026-12-09'),
      before: () => duty.diary.edit(at('2026-12-08'), {'text': '둘째 밤'}),
    );
    expect(find.byTooltip('다음 장'), findsOneWidget);
    await tap(tester, find.byTooltip('앞 장, 12월 8일'));
    expect(onPaper(find.text('둘째 밤')), findsOneWidget);
    await tap(tester, find.byTooltip('앞 장, 12월 7일'));
    expect(onPaper(find.text('둘째 밤')), findsNothing);
    // The day off has no page.
    await tap(tester, find.byTooltip('앞 장, 12월 5일'));
    expect(onPaper(find.text('12월 5일 토 · 이브닝')), findsOneWidget);

    await tester.fling(find.byType(DiaryPaper), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(onPaper(find.text('12월 7일 월 · 나이트')), findsOneWidget);
    await tester.fling(find.byType(DiaryPaper), const Offset(300, 0), 1200);
    await tester.pumpAndSettle();
    expect(onPaper(find.text('12월 5일 토 · 이브닝')), findsOneWidget);

    // While somebody writes, the page stays.
    await tap(tester, field('오늘을 한 줄로'));
    await tester.fling(find.byType(DiaryPaper), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(onPaper(find.text('12월 5일 토 · 이브닝')), findsOneWidget);
  });

  testWidgets('puts something else on it, on another paper', (tester) async {
    await open(tester, at('2026-12-09'));
    await tap(tester, item('하트'));
    await tap(tester, paper(PlainPaper.dot));
    final page = duty.diary.find(at('2026-12-09'))!;
    expect(page.item, 'heart');
    expect(page.paper, PlainPaper.dot);
    // It is not written on yet, so that there is no time either.
    expect(page.writtenAt, isNull);

    await tap(tester, item('콩이'));
    await tap(tester, paper(PlainPaper.blank));
    expect(duty.diary.find(at('2026-12-09')), isNull);
  });

  testWidgets('one of a photo is made from here, and stands on the page', (
    tester,
  ) async {
    await open(tester, at('2026-12-09'), plus: PlusLine());
    final make = item('사진으로 내 스티커 만들기, 10칸 중 0칸 씀');
    // Nothing came of it.
    await tap(tester, make);
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(duty.diary.find(at('2026-12-09')), isNull);

    late String made;
    await tester.runAsync(() async {
      made = await duty.decorBook.addItem(
        ownPicture(0x402010),
        name: '보리',
        look: OwnLook.photo,
      );
    });
    await tester.pumpAndSettle();
    await tap(tester, item('사진으로 내 스티커 만들기, 10칸 중 1칸 씀'));
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(duty.diary.find(at('2026-12-09'))!.item, made);
    expect(tester.widget<TrayCell>(item('보리')).isOn, isTrue);
    // The calendar stays as it was.
    expect(duty.decorBook.decor.value.items, isEmpty);
  });

  testWidgets('puts up a photo, but none of a paper', (tester) async {
    await open(tester, at('2026-12-09'));
    Future<void> pick(String way) async {
      await tester.tap(find.text(way));
      await tester.pump();
      final photo = DiaryPhotoController.instance;
      for (var i = 0; i < 200 && photo.isAdding.value; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
    }

    finder.paper = true;
    await pick('사진 고르기');
    expect(findText('넣지 않았어요'), findsOneWidget);
    expect(photos.files, isEmpty);

    finder.paper = false;
    await pick('사진 고르기');
    expect(findText('넣지 않았어요'), findsNothing);
    expect(onPaper(find.byType(PhotoPrint)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PhotoLine),
        matching: find.byType(OwnImage),
      ),
      findsOneWidget,
    );
    expect(photos.files.keys, [duty.diary.find(at('2026-12-09'))!.photo]);

    await tap(tester, find.text('빼기'));
    expect(onPaper(find.byType(PhotoPrint)), findsNothing);
    expect(duty.diary.find(at('2026-12-09')), isNull);
  });

  testWidgets('points out who could be recognised', (tester) async {
    await open(tester, at('2026-12-09'));
    await tester.enterText(field('오늘을 한 줄로'), '703호 김영희님 퇴원 준비');
    await tester.pumpAndSettle();
    expect(findText('환자를 알아볼 수 있는 정보 같아요'), findsOneWidget);
    await tap(tester, find.text('가려서 적기'));
    expect(findText('환자를 알아볼 수 있는 정보 같아요'), findsNothing);
    final text = duty.diary
        .find(at('2026-12-09'))!
        .answerTo(DiaryQuestion.text);
    expect(text, isNot(contains('703')));
    expect(text, isNot(contains('김영희')));
    expect(text, contains('퇴원 준비'));
  });

  testWidgets('throws a page away, with a way back', (tester) async {
    await open(
      tester,
      at('2026-12-09'),
      before: () => duty.diary.edit(at('2026-12-09'), {
        'text': '셋째 밤',
        'mood': 'tired',
        'paper': 'kraft',
      }),
    );
    final page = duty.diary.find(at('2026-12-09'));
    await tap(tester, find.text('이 장 지우기'));
    expect(duty.diary.pages.value, isEmpty);
    expect(onPaper(find.text('셋째 밤')), findsNothing);
    await tap(tester, find.text('되돌리기'));
    expect(duty.diary.find(at('2026-12-09')), page);
    expect(onPaper(find.text('셋째 밤')), findsOneWidget);

    // Another page has nothing to bring back.
    await tap(tester, find.text('이 장 지우기'));
    await tap(tester, find.byTooltip('앞 장, 12월 8일'));
    expect(find.text('되돌리기'), findsNothing);
  });

  testWidgets('asks a student about their practice', (tester) async {
    await open(
      tester,
      at('2026-12-10', DiaryRole.student),
      before: () => duty.diary.edit(at('2026-12-02', DiaryRole.student), {
        'text': '손 위생',
        'place': '성인간호 · 72병동',
      }),
    );
    expect(find.text('실습 일지'), findsOneWidget);
    expect(onPaper(find.text('12월 10일 목')), findsOneWidget);
    // The place of the last time stands there, though not as written yet.
    expect(onPaper(find.text('성인간호 · 72병동')), findsOneWidget);
    expect(tester.widget<EditableText>(field('실습지')).controller.text, '');

    await tester.enterText(field('오늘 한 일'), '활력징후 재기');
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(field('실습지')).controller.text,
      '성인간호 · 72병동',
    );
    // There was no practice on every day in between.
    await tap(tester, find.byTooltip('앞 장, 12월 2일'));
    expect(onPaper(find.text('손 위생')), findsOneWidget);
  });

  testWidgets('has room for large text', (tester) async {
    await open(
      tester,
      at('2026-12-09'),
      textScale: 2,
      before: () => duty.diary.edit(at('2026-12-09'), {
        'text': '셋째 밤. 새벽 네 시가 제일 길었다.' * 6,
      }),
    );
    expect(tester.takeException(), isNull);
    expect(onPaper(find.text('그럭저럭')), findsOneWidget);
  });
}
