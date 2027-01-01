import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';

void main() {
  // How much fits in a row depends on the letters.
  setUpAll(() async {
    final loader = FontLoader(FontFamily.pretendard);
    for (final weight in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.ttf'));
    }
    await loader.load();
  });
  tearDown(closeDutySpace);

  Finder spoken(String text) => find.bySemanticsLabel(RegExp(text));

  Future<DutySpaceFixture> open(
    WidgetTester tester,
    Size size, {
    double textScale = 1,
  }) async {
    final duty = await DutySpaceFixture.open(now: '2026-12-28 12:00');
    await pumpDutyPage(
      tester,
      const DutyRecordsView(),
      size: size,
      textScale: textScale,
    );
    return duty;
  }

  testWidgets('says what the page is, for how long and for when', (
    tester,
  ) async {
    for (final (width, isOneRow) in [
      (320.0, false),
      (360.0, true),
      (390.0, true),
      (1024.0, true),
    ]) {
      final duty = await open(tester, Size(width, 844));
      expect(tester.takeException(), isNull, reason: '$width');
      final title = tester.getRect(find.text('기록').first);
      final span = tester.getRect(find.text('월간'));
      final month = tester.getRect(find.text('2026년 12월'));
      expect(title.right, lessThan(span.left), reason: '$width');
      if (isOneRow) {
        expect(span.right, lessThan(month.left), reason: '$width');
        expect(month.center.dy, closeTo(title.center.dy, 1), reason: '$width');
      } else {
        expect(month.top, greaterThan(title.bottom), reason: '$width');
      }
      await tester.tap(spoken('^이전 달\$'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 11월'), findsOneWidget);
      expect(duty.calendar.currentDate.month, 11);
      await tester.tap(spoken('^연간 기록'));
      await tester.pumpAndSettle();
      await tester.tap(spoken('^다음 해\$'));
      await tester.pumpAndSettle();
      expect(find.text('2027년'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      closeDutySpace();
    }
    await open(tester, const Size(320, 844), textScale: 3);
    expect(tester.takeException(), isNull);
  });
}
