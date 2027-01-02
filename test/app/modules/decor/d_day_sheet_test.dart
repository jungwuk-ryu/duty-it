import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_sheet.dart';
import 'package:duty_it/app/modules/decor/widgets/developing_photo.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/photo_table.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  final onPage = find.descendant(
    of: find.byType(DutyCalendarView),
    matching: find.byType(DDayCard),
  );
  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(DDaySheet), matching: finder);

  /// The calendar, with what can be changed about its D-day over it.
  Future<void> open(WidgetTester tester, {bool moves = false}) async {
    await tester.runAsync(() async {
      duty = await openDecorated(pictures: MemoryPictures());
      Get.put(
        DDayPhotoController(
          picker: FakePicker(const [1, 1, 1, 1])
            ..file = await PhotoTable.photo(),
          finder: FakeFinder(),
        ),
      );
    });
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 2000),
      moves: moves,
    );
    await tester.pumpAndSettle();
    await tester.longPress(onPage);
    await tester.pumpAndSettle();
    expect(find.byType(DDaySheet), findsOneWidget);
  }

  testWidgets('opens when the card is held', (tester) async {
    await open(tester);
    expect(inSheet(find.byType(DDayCard)), findsOneWidget);
    await tester.enterText(inSheet(find.byType(TextField)), '바다');
    await tester.pumpAndSettle();
    expect(duty.decor.dDay?.name, '바다');
    await tester.tap(inSheet(find.text('완료')));
    await tester.pumpAndSettle();
    expect(find.byType(DDaySheet), findsNothing);
    expect(
      find.descendant(of: onPage, matching: find.text('바다')),
      findsOneWidget,
    );
  });

  testWidgets('has another day picked on a calendar', (tester) async {
    await open(tester);
    await tester.tap(inSheet(find.text('12월 24일 (목)')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('30'),
      ),
    );
    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    expect(duty.decor.dDay?.date, dutyDate('2026-12-30'));
  });

  testWidgets('ends the count and goes with it', (tester) async {
    await open(tester);
    await tester.tap(inSheet(find.text('디데이 그만 세기')));
    await tester.pumpAndSettle();
    expect(duty.decor.dDay, isNull);
    expect(find.byType(DDaySheet), findsNothing);
    expect(
      find.descendant(of: onPage, matching: find.byType(InkWell)),
      findsNothing,
    );
  });

  testWidgets('has a sticker stand on the card in place of a photo', (
    tester,
  ) async {
    await open(tester);
    Finder onCard(Finder card) =>
        find.descendant(of: card, matching: find.byType(ItemPicture));
    expect(onCard(onPage), findsNothing);
    await tester.tap(inSheet(find.bySemanticsLabel(DecorItem.heart.name)));
    await tester.pumpAndSettle();
    expect(duty.decor.dDayItem, DecorItem.heart);
    expect(onCard(onPage), findsOneWidget);
    expect(onCard(inSheet(find.byType(DDayCard))), findsOneWidget);
    expect(inSheet(findText('카드에 붙인 스티커')), findsOneWidget);
    await tester.tap(inSheet(find.text('빼기')));
    await tester.pumpAndSettle();
    expect(onCard(onPage), findsNothing);
  });

  testWidgets('shows a photo come out while it is looked at', (tester) async {
    await open(tester, moves: true);
    await tester.tap(inSheet(find.text('사진 고르기')));
    await tester.pump();
    final photo = DDayPhotoController.instance;
    expect(photo.isAdding.value, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    // On the page, on the card in the sheet and beside the way to another.
    expect(find.byType(DevelopingPhoto), findsNWidgets(3));
    expect(find.byType(OwnImage), findsNothing);
    for (var i = 0; i < 200 && photo.isAdding.value; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(photo.picked.value, isNull);
    // Nothing goes on moving once it is clear.
    await tester.pumpAndSettle();
    expect(find.byType(OwnImage), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(DevelopingPhoto),
        matching: find.byType(ImageFiltered),
      ),
      findsNothing,
    );
  });
}
