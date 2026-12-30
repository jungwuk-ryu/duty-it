import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/widget_paper_ground.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

const _channel = MethodChannel('test/widget_settings');

/// What the page on the widgets lets somebody set about the look of those on
/// their home screen.
void main() {
  late DutySpaceFixture duty;
  late HomeWidgetService service;
  late FakeFirebaseAuth auth;

  /// The files handed over, in order.
  late List<String> saved;
  late List<Object?> installed;
  late bool failsToSave;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    dotenv.testLoad(fileInput: 'server=https://example.test');
    auth = FakeFirebaseAuth();
    saved = [];
    installed = [
      {'kind': 'duty', 'size': 'medium'},
    ];
    failsToSave = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'installed') return installed;
          if (call.method != 'save') return null;
          if (failsToSave) throw PlatformException(code: 'storage');
          saved.add(call.arguments['file'] as String);
          return null;
        });
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    Get.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    await auth.changes.close();
    dotenv.clean();
  });

  Future<void> open(WidgetTester tester, {DecorPaper? paper}) async {
    duty = await DutySpaceFixture.open(
      now: '2026-12-28 12:00',
      ids: 'D D E E O O N N O',
    );
    duty.decorBook.setPaper(paper);
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        auth: auth,
        box: box,
        loadSchedule: (_) async => null,
        canPresent: () => false,
        logEvent: (_, _) {},
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
      permanent: true,
    );
    await tester.pump();
    service.markNavigationReady();
    await tester.pump(const Duration(seconds: 1));
    await pumpDutyPage(
      tester,
      const HomeWidgetSettingsView(),
      size: const Size(390, 2600),
    );
  }

  Future<void> close(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = null;
    // A snack bar goes only while there is something to draw it.
    for (var second = 0; second < 10; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    await Get.delete<HomeWidgetService>(force: true);
    closeDutySpace();
  }

  final paperRow = find.widgetWithText(SettingsToggleTile, '꾸민 달력 그대로');

  testWidgets('the weeks can lie on the paper of the calendar, or not', (
    tester,
  ) async {
    await open(tester, paper: PixelScene.sea);
    // The next duty alone has the sky of the hour.
    expect(paperRow, findsNothing);
    for (final size in ['2주', '한 달']) {
      await tester.tap(find.text(size));
      await tester.pumpAndSettle();
      expect(tester.widget<SettingsToggleTile>(paperRow).checked, isTrue);
      expect(find.byType(WidgetPaperGround), findsOneWidget);
    }
    await tester.tap(paperRow);
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsToggleTile>(paperRow).checked, isFalse);
    expect(find.byType(WidgetPaperGround), findsNothing);
    expect(service.showsPaper.value, isFalse);
    await tester.tap(paperRow);
    await tester.pumpAndSettle();
    expect(find.byType(WidgetPaperGround), findsOneWidget);
    await close(tester);
  });

  testWidgets('a plain calendar has nothing to choose there', (tester) async {
    await open(tester);
    await tester.tap(find.text('한 달'));
    await tester.pumpAndSettle();
    expect(paperRow, findsNothing);
    // Until it lies on a paper.
    duty.decorBook.setPaper(PlainPaper.kraft);
    await tester.pumpAndSettle();
    expect(paperRow, findsOneWidget);
    await close(tester);
  });

  group('widgets that stand still', () {
    final row = find.widgetWithText(SettingsTile, '위젯 다시 그리기');

    testWidgets('are drawn anew, with a word on that', (tester) async {
      await open(tester);
      saved.clear();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(findText('위젯을 다시 그렸어요'), findsOneWidget);
      expect(saved, containsAll(['duty', 'paper', 'settings']));
      failsToSave = true;
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(findText('위젯을 다시 그리지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      await close(tester);
    });

    testWidgets('need to be there to stand still', (tester) async {
      installed = [];
      await open(tester);
      expect(row, findsNothing);
      installed = [
        {'kind': 'schedule', 'size': 'small'},
      ];
      await service.refreshInstalled();
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      await close(tester);
    });

    for (final (platform, isAndroid) in [
      (TargetPlatform.android, true),
      (TargetPlatform.iOS, false),
    ]) {
      testWidgets('have their reasons told on $platform', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await open(tester);
        expect(
          findTextContaining('강제 종료'),
          isAndroid ? findsOneWidget : findsNothing,
        );
        expect(
          findTextContaining('회색'),
          isAndroid ? findsOneWidget : findsNothing,
        );
        await close(tester);
      });
    }
  });
}
