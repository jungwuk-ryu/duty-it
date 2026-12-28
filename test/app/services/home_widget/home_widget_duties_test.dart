import 'dart:convert';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_offers.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';

const _channel = MethodChannel('test/duty_widgets');

/// Every day of December 2026.
const _december =
    'D D E E O O N N O O D D E O D D E E O O N N N O D D N N O O E';

/// The roster on its way to the widgets of the home screen, and the one time
/// they are offered.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late DutySpaceFixture duty;
  late LocalBox box;
  late FakeFirebaseAuth auth;
  late HomeWidgetService service;
  late List<MethodCall> sent;
  late List<HomeWidgetOffer> offers;
  late List<Object?> installed;
  late bool failsToSave;
  late bool isRosterOpen;

  setUp(() {
    sent = [];
    offers = [];
    installed = [];
    failsToSave = false;
    isRosterOpen = true;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      sent.add(call);
      return switch (call.method) {
        'installed' => installed,
        'save' when failsToSave => throw PlatformException(code: 'storage'),
        _ => null,
      };
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    await auth.changes.close();
  });

  /// What the widgets were given, one after the other.
  List<Object?> saved([String file = 'duty']) => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == file)
        jsonDecode(call.arguments['text'] as String),
  ];

  Object? written() => jsonDecode(
    jsonEncode(
      WidgetDuty.of(
        duty.store.roster.value,
        today: duty.now,
        timing: duty.store.timing.value,
      ),
    ),
  );

  void start(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    String ids = '',
  }) => testWidgets(name, (tester) async {
    duty = await DutySpaceFixture.open(now: '2026-12-28 12:00', ids: ids);
    box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    auth = FakeFirebaseAuth();
    service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        auth: auth,
        box: box,
        loadSchedule: (_) async => null,
        presentOffer: (offer) async => offers.add(offer),
        canPresent: () => true,
        isRosterOpen: () => isRosterOpen,
        logEvent: (_, _) {},
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
      permanent: true,
    );
    await tester.pump();
    await body(tester);
    closeDutySpace();
  });

  const shortly = Duration(milliseconds: 501);

  group('the roster', () {
    start('is handed over once the main screen is up', (tester) async {
      expect(saved(), isEmpty);
      service.markNavigationReady();
      await tester.pump();
      expect(saved(), [written()]);
      expect((saved().single! as Map)['days'], isNotEmpty);
    }, ids: _december);

    start('follows a change once the hand rests', (tester) async {
      service.markNavigationReady();
      await tester.pump();
      sent.clear();
      for (final id in ['D', 'E', 'N']) {
        duty.store.setDuties({dutyDate('2026-12-29'): id});
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(saved(), isEmpty);
      await tester.pump(shortly);
      expect(saved(), [written()]);

      duty.store.saveTiming(
        commuteMinutes: 40,
        prepareMinutes: 60,
        earlyMinutes: 0,
      );
      await tester.pump(shortly);
      expect(saved(), hasLength(2));
      expect(saved().last, written());
    });

    start('is not handed over again as it was', (tester) async {
      service.markNavigationReady();
      await tester.pump();
      sent.clear();
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      duty.now = dutyTime('2026-12-28 23:59');
      await service.refreshDuties();
      expect(saved(), isEmpty);
      // The next day it reaches a day further.
      duty.now = dutyTime('2026-12-29 00:00');
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(saved(), [written()]);
    }, ids: _december);

    start('is there before the person looks at the home screen', (
      tester,
    ) async {
      service.markNavigationReady();
      await tester.pump();
      sent.clear();
      duty.store.setDuties({dutyDate('2026-12-29'): 'D'});
      service.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump();
      expect(saved(), [written()]);
      await tester.pump(shortly);
      expect(saved(), hasLength(1));
    });

    start('stays as it is while the phone cannot read it', (tester) async {
      final locked = LocalBox.open(MemoryStorage()..isReadable = false);
      await locked.initStorage;
      await Get.delete<DutyStore>(force: true);
      Get.put(DutyStore(box: locked));
      service.markNavigationReady();
      await tester.pump();
      expect(saved(), isEmpty);
    });

    start('is tried again where there was no room for it', (tester) async {
      failsToSave = true;
      service.markNavigationReady();
      await tester.pump();
      failsToSave = false;
      sent.clear();
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(saved(), [written()]);
    }, ids: _december);

    start('belongs to the phone, whoever signs in or out', (tester) async {
      auth.signInAs('A');
      service.markNavigationReady();
      await tester.pump();
      sent.clear();
      auth.signInAs(null);
      await service.clear();
      await tester.pump(const Duration(seconds: 1));
      expect(saved('schedule'), isNotEmpty);
      expect(saved(), isEmpty);
    }, ids: _december);

    start('is worth a widget to a nurse, or to whoever has one', (
      tester,
    ) async {
      final settings = SettingsViewController();
      expect(service.hasDuties, isFalse);
      expect(settings.homeWidgetNames, '내 일정, 새 공고');
      duty.fill('2026-12-28', 'D');
      expect(service.hasDuties, isTrue);
      expect(settings.homeWidgetNames, '내 근무, 내 일정, 새 공고');
    });
  });

  group('the widget is offered', () {
    const offered = Duration(seconds: 10);

    Future<void> ready(WidgetTester tester) async {
      service.markNavigationReady();
      await tester.pump();
    }

    start('once a whole month is in, after what is said of it', (tester) async {
      await ready(tester);
      duty.fill('2026-12-01', _december);
      await tester.pump(const Duration(seconds: 8));
      expect(offers, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(offers.single.kind, HomeWidgetKind.duty);
      expect(offers.single.size, HomeWidgetSize.medium);

      // However it closed, it does not come again.
      duty.now = dutyTime('2026-12-30 12:00');
      duty.fill('2027-01-01', _december);
      await tester.pump(offered);
      expect(offers, hasLength(1));
    });

    start('for the month to come as well', (tester) async {
      await ready(tester);
      duty.fill('2027-01-01', _december);
      await tester.pump(offered);
      expect(offers, hasLength(1));
    });

    start('not for part of a month, nor for a month gone by', (tester) async {
      await ready(tester);
      duty.fill('2026-10-01', _december);
      await tester.pump(offered);
      duty.fill('2026-12-02', _december);
      await tester.pump(offered);
      expect(offers, isEmpty);
    });

    start('not for a roster that was there before', (tester) async {
      await ready(tester);
      await tester.pump(offered);
      expect(offers, isEmpty);
    }, ids: _december);

    start('not while the brush is out', (tester) async {
      await ready(tester);
      duty.space.startPainting();
      duty.fill('2026-12-01', _december);
      await tester.pump(offered);
      expect(offers, isEmpty);
      duty.space.stopPainting();
      await tester.pump(offered);
      expect(offers, hasLength(1));
    });

    start('not away from the roster', (tester) async {
      await ready(tester);
      isRosterOpen = false;
      duty.fill('2026-12-01', _december);
      await tester.pump(offered);
      expect(offers, isEmpty);
    });

    start('not to somebody who has it', (tester) async {
      installed = [
        {'kind': 'duty', 'size': 'large'},
      ];
      await ready(tester);
      duty.fill('2026-12-01', _december);
      await tester.pump(offered);
      expect(offers, isEmpty);
    });

    start('not on the day of another introduction', (tester) async {
      await HomeWidgetOffers(
        box: box,
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ).markIntroduced();
      await ready(tester);
      duty.fill('2026-12-01', _december);
      await tester.pump(offered);
      expect(offers, isEmpty);

      duty
        ..now = dutyTime('2026-12-29 12:00')
        ..store.setDuties({dutyDate('2026-12-31'): 'D'});
      await tester.pump(offered);
      expect(offers, hasLength(1));
    });
  });

  start('Android is told which size to place', (tester) async {
    final platform = HomeWidgetPlatform(
      channel: _channel,
      platform: TargetPlatform.android,
    );
    await platform.pin(HomeWidgetKind.duty, size: HomeWidgetSize.large);
    expect(sent.last.arguments['kind'], 'duty');
    expect(sent.last.arguments['size'], 'large');
  });
}
