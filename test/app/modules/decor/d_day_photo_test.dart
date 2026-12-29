import 'dart:typed_data';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/photo_table.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;
  late MemoryPictures pictures;
  late FakePicker picker;
  late FakeFinder finder;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  /// The calendar while its D-day is worked on.
  Future<void> open(WidgetTester tester, {Uint8List? file}) async {
    pictures = MemoryPictures();
    finder = FakeFinder();
    await tester.runAsync(() async {
      duty = await openDecorated(pictures: pictures);
      picker = FakePicker(const [1, 1, 1, 1])
        ..file = file ?? await PhotoTable.photo();
    });
    Get.put(DDayPhotoController(picker: picker, finder: finder));
    await pumpDutyPage(
      tester,
      const Scaffold(
        extendBody: true,
        body: DutyCalendarView(),
        bottomNavigationBar: CalendarTraySwitcher(child: SizedBox(height: 60)),
      ),
    );
    duty.decor.start(tool: DecorTool.dDay);
    await tester.pumpAndSettle();
  }

  Finder inTray(Finder finder) =>
      find.descendant(of: find.byType(DecorTray), matching: finder);
  Finder onCard(Finder finder) =>
      find.descendant(of: find.byType(DDayCard), matching: finder);

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String way) async {
    await tester.tap(inTray(find.text(way)));
    await tester.pump();
    final photo = DDayPhotoController.instance;
    for (var i = 0; i < 200 && photo.isAdding.value; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(photo.isAdding.value, isFalse);
    await tester.pumpAndSettle();
  }

  String? image() => duty.decorBook.decor.value.dDay?.image;

  testWidgets('a photo goes beside the day, and off again', (tester) async {
    await open(tester);
    expect(onCard(find.byType(OwnImage)), findsNothing);
    expect(inTray(findText('사진 한 장을 곁들여요')), findsOneWidget);

    await pick(tester, '사진 고르기');
    expect(picker.most, 1);
    expect(picker.forgot, isTrue);
    expect(onCard(find.byType(OwnImage)), findsOneWidget);
    // Only its small square is kept.
    expect(pictures.files.keys, [image()]);
    expect(pictures.files.values.single, isNot(picker.file));

    await tap(tester, find.byTooltip('되돌리기'));
    expect(image(), isNull);
    expect(onCard(find.byType(OwnImage)), findsNothing);
    await tap(tester, find.byTooltip('다시 하기'));
    expect(onCard(find.byType(OwnImage)), findsOneWidget);
    await tap(tester, inTray(find.text('빼기')));
    expect(image(), isNull);
    expect(inTray(find.text('사진 고르기')), findsOneWidget);
  });

  testWidgets('stays with another day, and goes when the count ends', (
    tester,
  ) async {
    await open(tester);
    await pick(tester, '사진 고르기');
    final before = image();
    duty.decor.pickDDay(DateTime.utc(2026, 12, 30));
    await tester.pumpAndSettle();
    expect(duty.decorBook.decor.value.dDay!.date, DateTime.utc(2026, 12, 30));
    expect(image(), before);
    await tap(tester, inTray(find.text('그만 세기')));
    expect(find.byType(OwnImage), findsNothing);
  });

  testWidgets('one of papers is not taken', (tester) async {
    await open(tester);
    finder.paper = true;
    await pick(tester, '사진 고르기');
    expect(inTray(findText('넣지 않았어요')), findsOneWidget);
    expect(
      inTray(findText('화면이나 서류가 찍힌 사진 같아요. 환자 정보가 보일 수 있어요')),
      findsOneWidget,
    );
    expect(image(), isNull);
    expect(pictures.files, isEmpty);

    // The next one is judged by itself.
    finder.paper = false;
    await pick(tester, '사진 고르기');
    expect(inTray(findText('넣지 않았어요')), findsNothing);
    expect(image(), isNotNull);
  });

  testWidgets('where the phone cannot tell, somebody is to look', (
    tester,
  ) async {
    await open(tester);
    finder.paper = null;
    await pick(tester, '사진 고르기');
    expect(image(), isNotNull);
    expect(inTray(findText('환자 정보가 보이는 사진은 빼주세요')), findsOneWidget);
    // It has been said.
    duty.decor.take(DecorTool.item);
    await tester.pumpAndSettle();
    duty.decor.take(DecorTool.dDay);
    await tester.pumpAndSettle();
    expect(inTray(findText('카드에 곁들인 사진')), findsOneWidget);
  });

  testWidgets('what went wrong is said beside it', (tester) async {
    await open(tester, file: Uint8List.fromList([1, 2, 3]));
    await pick(tester, '사진 고르기');
    expect(inTray(findText('넣지 못했어요')), findsOneWidget);
    expect(
      inTray(findText('사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요')),
      findsOneWidget,
    );
    await tester.runAsync(() async => picker.file = await PhotoTable.photo());
    pictures.isFull = true;
    await pick(tester, '사진 고르기');
    expect(inTray(findText('기기에 저장하지 못했어요. 저장 공간을 확인해주세요')), findsOneWidget);
    expect(image(), isNull);
  });

  testWidgets('goes out of sight with the other decorations', (tester) async {
    await open(tester);
    await pick(tester, '사진 고르기');
    duty.decor.finish();
    await tester.pumpAndSettle();
    expect(find.byType(OwnImage), findsOneWidget);
    duty.decor.isClean.value = true;
    await tester.pumpAndSettle();
    // The count is no decoration.
    expect(onCard(find.textContaining('까지 근무')), findsOneWidget);
    expect(find.byType(OwnImage), findsNothing);
  });
}
