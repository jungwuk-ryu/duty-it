import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/d_day_widget_preview.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';

const _channel = MethodChannel('test/d_day_widgets');

/// The D-day on its way to the widget.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late DutySpaceFixture duty;
  late FakeFirebaseAuth auth;
  late HomeWidgetService service;
  late List<MethodCall> sent;

  setUp(() {
    sent = [];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      sent.add(call);
      return call.method == 'installed' ? <Object?>[] : null;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    await auth.changes.close();
    closeDutySpace();
  });

  List<Map<String, dynamic>> saved() => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == 'd_day')
        jsonDecode(call.arguments['text'] as String) as Map<String, dynamic>,
  ];

  Future<void> serve() async {
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    auth = FakeFirebaseAuth()..signInAs('A');
    service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        auth: auth,
        box: box,
        loadSchedule: (_) async => null,
        canPresent: () => true,
        logEvent: (_, _) {},
        now: () => DateTime.utc(2026, 12, 8, 3),
      ),
      permanent: true,
    );
  }

  const shortly = Duration(milliseconds: 600);

  testWidgets('is handed over with what there is to do until then', (
    tester,
  ) async {
    await tester.runAsync(() async {
      duty = await openDecorated();
      await serve();
      service.markNavigationReady();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final file = saved().single;
      expect(file['date'], '2026-12-24');
      expect(file['name'], '크리스마스 이브');
      expect((file['moments'] as List).first['line'], startsWith('근무 '));
      expect(file, isNot(contains('picture')));

      // A sticker goes along as its file.
      sent.clear();
      duty.decor.putBesideDDay(DecorItem.heart);
      await Future<void>.delayed(shortly);
      expect(saved().single['isPhoto'], isFalse);
      expect(
        utf8.decode(
          base64Decode(saved().single['picture'] as String).sublist(0, 4),
        ),
        'RIFF',
      );

      // Nothing new, nothing sent.
      await duty.store.records.save();
      await Future<void>.delayed(shortly);
      expect(saved(), hasLength(1));

      duty.decor.stopCounting();
      await Future<void>.delayed(shortly);
      expect(saved().last, isNot(contains('date')));
      expect(saved().last['title'], '디데이를 정해 주세요');
    });
  });

  testWidgets('has the photo beside it', (tester) async {
    await tester.runAsync(() async {
      final sea = ownPicture(0x3377AA);
      duty = await openDecorated(pictures: MemoryPictures());
      await duty.decorBook.setDDayPicture(sea);
      await serve();
      service.markNavigationReady();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(saved().single['isPhoto'], isTrue);
      expect(base64Decode(saved().single['picture'] as String), sea);
    });
  });

  testWidgets('only counts the days for those without a roster', (
    tester,
  ) async {
    await tester.runAsync(() async {
      duty = await openDecorated(role: DutyRole.student);
      await serve();
      service.markNavigationReady();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(saved().single['date'], '2026-12-24');
      expect(saved().single, isNot(contains('moments')));
    });
  });

  testWidgets('a tap leads to the day, or to the way to choose one', (
    tester,
  ) async {
    duty = await openDecorated();
    await serve();
    service
      ..markNavigationReady()
      ..handleLink(Uri.parse('dutyit://d-day?from=d_day_lock'));
    await tester.pump(shortly);
    expect(duty.tabs.opened.last, MainViewController.calendar);
    expect(duty.space.requestedDay.value, dutyDate('2026-12-24'));
    expect(duty.decor.isOn.value, isFalse);

    duty.decorBook.setDDay(null);
    service.handleLink(Uri.parse('dutyit://d-day'));
    expect(duty.decor.isOn.value, isTrue);
    expect(duty.decor.tool.value, DecorTool.dDay);
    await tester.pump(shortly);
  });

  testWidgets('has its place among the widgets', (tester) async {
    duty = await openDecorated();
    await serve();
    unawaited(service.refreshInstalled());
    await tester.pump(shortly);
    expect(SettingsViewController().homeWidgetNames, '내 근무, 디데이, 내 일정, 새 공고');
    await pumpDutyPage(
      tester,
      const HomeWidgetSettingsView(),
      size: const Size(390, 4200),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(DDayWidgetPreview),
        matching: find.text('D-16'),
      ),
      findsOneWidget,
    );
  });
}
