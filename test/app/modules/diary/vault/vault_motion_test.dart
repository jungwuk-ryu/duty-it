import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/locking_text.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/open_diary.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/page_pair.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../../helpers/duty_space.dart';
import '../../../../helpers/memory_box.dart';
import '../../../../helpers/own_pictures.dart';
import '../../../../helpers/shown_text.dart';
import '../../../../helpers/turned_on_diary.dart';
import '../../../../helpers/vault_line.dart';

/// The other tests of these screens hold everything still.
void main() {
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());

  /// Steps through [time] as a phone does, and looks at every frame.
  Future<void> run(
    WidgetTester tester, {
    Duration time = const Duration(milliseconds: 800),
    void Function()? look,
  }) async {
    for (var at = Duration.zero; at < time; at += _frame) {
      await tester.pump(_frame);
      expect(tester.takeException(), isNull);
      look?.call();
    }
  }

  testWidgets('a page is locked letter by letter, and opened again', (
    tester,
  ) async {
    final page = DiaryPage.blank(
      DiaryRole.nurse,
      DateTime.utc(2026, 12, 17),
    ).edited({'text': '입원이 몰린 날. 그래도 하나씩 하니 끝이 났다.'}, now: DateTime(2026));
    Widget pair(double share, {bool isCut = false}) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: PagePair(
          page,
          count: 3,
          share: share,
          isLocked: share == 1,
          isThere: false,
          isCut: isCut,
          roster: DutyRoster.empty,
          now: DateTime.utc(2026, 12, 18, 12),
        ),
      ),
    );
    String locked() => tester
        .widget<RichText>(
          find.descendant(
            of: find.byType(LockingText).last,
            matching: find.byType(RichText),
          ),
        )
        .text
        .toPlainText()
        // It keeps short words whole.
        .replaceAll('\u2060', '');

    await tester.pumpWidget(pair(0));
    expect(locked(), contains('그래도'));
    final seen = <String>{};
    await tester.pumpWidget(pair(.5));
    await run(tester, look: () => seen.add(locked()));
    // It takes a few steps to get there.
    expect(seen.length, greaterThan(3));
    expect(locked(), matches(RegExp('[가-힣]')));
    expect(locked(), matches(RegExp('[A-Za-z0-9]{2}')));
    final half = locked();
    await tester.pumpWidget(pair(1));
    await run(tester);
    expect(locked(), isNot(matches(RegExp('[가-힣]'))));
    await tester.pumpWidget(pair(.5));
    await run(tester);
    expect(locked(), half);

    // The keyboard comes up.
    final height = tester.getSize(find.byType(PagePair)).height;
    await tester.pumpWidget(pair(.5, isCut: true));
    await run(tester);
    expect(tester.getSize(find.byType(PagePair)).height, lessThan(height));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('the locked pages spread as they open', (tester) async {
    Widget pages({required bool isOpen}) => MaterialApp(
      theme: AppTheme.light,
      home: Center(child: LockedPages(isOpen: isOpen)),
    );
    await tester.pumpWidget(pages(isOpen: false));
    await tester.pumpWidget(pages(isOpen: true));
    await run(tester);
    await tester.pumpWidget(pages(isOpen: false));
    await run(tester);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a wrong password shakes them, the right one opens them', (
    tester,
  ) async {
    final (server, _) = await turnedOn([3, 4]);
    final line = VaultLine(server);
    final duty = await DutySpaceFixture.open(
      now: '2026-12-10 12:00',
      ids: 'O D D E',
      diary: MemoryPictures(),
      vault: line,
    );
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    // There is no room for a line at the bottom here.
    duty.vault.onNews = null;
    var opened = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: OpenDiary(
            duty.vault,
            onOpened: () => opened++,
            onGone: (_) => fail('it is there'),
          ),
        ),
      ),
    );
    await run(tester);
    double place() => tester.getCenter(find.byType(LockedPages)).dx;
    final still = place();
    Future<void> attempt(String password) async {
      await tester.enterText(find.byType(TextField), password);
      await tester.pump();
      await tester.tap(find.widgetWithText(AppNormalButton, '열기'));
    }

    await attempt('river-cloud-lamp-tigre');
    final places = <double>{};
    await run(tester, look: () => places.add(place()));
    expect(findTextContaining('비밀번호가 달라요'), findsOneWidget);
    expect(places.reduce((a, b) => a < b ? a : b), lessThan(still - 4));
    expect(places.reduce((a, b) => a > b ? a : b), greaterThan(still + 4));
    expect(place(), still);

    await attempt(vaultPassword);
    await run(tester, time: const Duration(milliseconds: 400));
    // They are seen to open before they are gone.
    expect(opened, 0);
    expect(tester.widget<LockedPages>(find.byType(LockedPages)).isOpen, isTrue);
    await run(tester, time: const Duration(seconds: 1));
    expect(opened, 1);
    await tester.pumpWidget(const SizedBox());
    duty.vault.onClose();
    closeDutySpace();
    await tester.pump(const Duration(seconds: 10));
  });
}

const _frame = Duration(milliseconds: 16);
