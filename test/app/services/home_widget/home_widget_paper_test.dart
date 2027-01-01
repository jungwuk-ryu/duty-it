import 'dart:convert';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

const _channel = MethodChannel('test/paper_widgets');

/// Remembers the papers that were to be kept. An Android phone has them in a
/// file, without a word to the system.
class _Platform extends HomeWidgetPlatform {
  _Platform(TargetPlatform platform)
    : super(channel: _channel, platform: platform);

  final papers = <Object?>[];

  @override
  Future<bool> savePaper(Map<String, Object?> paper) {
    papers.add(jsonDecode(jsonEncode(paper)));
    return super.savePaper(paper);
  }
}

/// The paper of the calendar on its way to the widgets of the home screen, and
/// drawing them anew.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late DutySpaceFixture duty;
  late LocalBox box;
  late FakeFirebaseAuth auth;
  late HomeWidgetService service;
  late _Platform phone;
  late List<MethodCall> sent;
  late bool failsToSave;

  /// What the system answers when it is asked whether it takes a paper.
  late Object? takesPaper;

  setUp(() {
    dotenv.testLoad(fileInput: 'server=https://example.test');
    sent = [];
    failsToSave = false;
    takesPaper = null;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      sent.add(call);
      return switch (call.method) {
        'installed' => const <Object?>[],
        'takesPaper' => takesPaper,
        'save' when failsToSave => throw PlatformException(code: 'storage'),
        _ => null,
      };
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    await auth.changes.close();
    dotenv.clean();
  });

  /// What the widgets were given, one after the other.
  List<Object?> saved([String file = 'paper']) => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == file)
        jsonDecode(call.arguments['text'] as String),
  ];

  Object? on(DecorPaper? paper, {bool? isAlwaysNight}) => jsonDecode(
    jsonEncode(
      WidgetPaper.of(
        Decor(paperCode: paper?.code, isAlwaysNight: isAlwaysNight),
      ),
    ),
  );

  HomeWidgetService made(TargetPlatform platform) => HomeWidgetService(
    platform: phone = _Platform(platform),
    auth: auth,
    box: box,
    loadSchedule: (_) async => null,
    canPresent: () => true,
    logEvent: (_, _) {},
    now: () => duty.now.subtract(const Duration(hours: 9)),
  );

  void start(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    TargetPlatform platform = TargetPlatform.iOS,
    Map<String, Object?> kept = const {},
  }) => testWidgets(name, (tester) async {
    duty = await DutySpaceFixture.open(
      now: '2026-12-28 12:00',
      first: '2026-12-01',
      ids: 'D E N O',
    );
    box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    for (final MapEntry(:key, :value) in kept.entries) {
      await box.write(key, value);
    }
    auth = FakeFirebaseAuth();
    service = Get.put(made(platform), permanent: true);
    await tester.pump();
    await body(tester);
    closeDutySpace();
  });

  const shortly = Duration(milliseconds: 501);

  start('the paper is handed over with the roster, and when another one is '
      'chosen', (tester) async {
    duty.decorBook.setPaper(PixelScene.sea);
    service.markNavigationReady();
    await tester.pump(shortly);
    expect(saved().last, on(PixelScene.sea));

    sent.clear();
    duty.decorBook.setPaper(PlainPaper.kraft);
    duty.decorBook.setPaper(const SceneOfTheMonth());
    await tester.pump(shortly);
    expect(saved(), [on(const SceneOfTheMonth())]);

    duty.decorBook.setAlwaysNight(true);
    await tester.pump(shortly);
    expect(saved().last, on(const SceneOfTheMonth(), isAlwaysNight: true));

    // A sticker is not on the widgets, and wakes none.
    sent.clear();
    duty.decorBook.putItem(dutyDate('2026-12-10'), 'kong');
    await tester.pump(shortly);
    expect(saved(), isEmpty);

    duty.decorBook.setPaper(null);
    await tester.pump(shortly);
    expect(saved(), [
      {'version': 1},
    ]);
    expect(service.papered, isNull);
  });

  start('they stay plain for whoever wants that, from then on', (tester) async {
    duty.decorBook.setPaper(PlainPaper.dusk);
    service.markNavigationReady();
    await tester.pump(shortly);
    expect(service.showsPaper.value, isTrue);
    expect(service.paperShown?.paper, PlainPaper.dusk);

    expect(await service.setShowsPaper(false), isTrue);
    expect(saved().last, {'version': 1});
    expect(
      (service.papered?.paper, service.paperShown),
      (PlainPaper.dusk, null),
    );
    await tester.pump(shortly);
    duty.decorBook.setPaper(PlainPaper.snow);
    await tester.pump(shortly);
    expect(saved().last, {'version': 1});
    final again = made(TargetPlatform.iOS)..onInit();
    await tester.pump();
    expect(again.showsPaper.value, isFalse);
    again.onClose();

    expect(await service.setShowsPaper(true), isTrue);
    expect(saved().last, on(PlainPaper.snow));
  });

  start('the choice of before counts from the start', (tester) async {
    duty.decorBook.setPaper(PlainPaper.dusk);
    service.markNavigationReady();
    await tester.pump(shortly);
    expect(service.showsPaper.value, isFalse);
    expect(saved(), [
      {'version': 1},
    ]);
  }, kept: {'showsPaper': false});

  start('a switch that could not be kept goes back', (tester) async {
    await pumpDutyPage(tester, const SizedBox());
    duty.decorBook.setPaper(PlainPaper.dusk);
    service.markNavigationReady();
    await tester.pump(shortly);
    failsToSave = true;
    expect(await service.setShowsPaper(false), isFalse);
    expect(service.showsPaper.value, isTrue);
    expect(box.hasData('showsPaper'), isFalse);
    await tester.pump(const Duration(milliseconds: 300));
    expect(findTextContaining('위젯 설정을 저장하지 못했어요'), findsOneWidget);
    // The widgets get it all the same, once there is room.
    failsToSave = false;
    sent.clear();
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(saved(), [on(PlainPaper.dusk)]);
    for (var second = 0; second < 10; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
  });

  start('a paper that did not get there is brought along later', (
    tester,
  ) async {
    service.markNavigationReady();
    await tester.pump(shortly);
    failsToSave = true;
    duty.decorBook.setPaper(PlainPaper.snow);
    await tester.pump(shortly);
    failsToSave = false;
    sent.clear();
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(saved(), [on(PlainPaper.snow)]);
  });

  start('the paper is there as soon as the app is left', (tester) async {
    service.markNavigationReady();
    await tester.pump(shortly);
    sent.clear();
    duty.decorBook.setPaper(PlainPaper.snow);
    await tester.pump();
    expect(saved(), isEmpty);
    service.didChangeAppLifecycleState(AppLifecycleState.hidden);
    await tester.pump();
    expect(saved(), [on(PlainPaper.snow)]);
  });

  start('what is on the widgets stays while the phone cannot read the paper', (
    tester,
  ) async {
    final locked = LocalBox.open(MemoryStorage()..isReadable = false);
    await locked.initStorage;
    await Get.delete<DutyStore>(force: true);
    Get.put(DutyStore(box: locked));
    service.markNavigationReady();
    await tester.pump(shortly);
    expect(saved(), isEmpty);
  });

  for (final answer in [true, false, null]) {
    start('an Android phone says for itself whether it takes one: $answer', (
      tester,
    ) async {
      takesPaper = answer;
      duty.decorBook.setPaper(PixelScene.sea);
      service.markNavigationReady();
      await tester.pump(shortly);
      expect(service.papered?.paper, answer == true ? PixelScene.sea : null);
      // Not a plain one before the phone has said so.
      expect(phone.papers, [
        answer == true ? on(PixelScene.sea) : {'version': 1},
      ]);
      service.onClose();
    }, platform: TargetPlatform.android);
  }

  group('drawing them anew', () {
    start('hands over all there is, as it is now', (tester) async {
      duty.decorBook.setPaper(PlainPaper.grid);
      service.markNavigationReady();
      await tester.pump(shortly);
      sent.clear();
      expect(await service.redraw(), isTrue);
      await tester.pump();
      for (final file in ['duty', 'under_duty', 'paper', 'settings']) {
        expect(saved(file), hasLength(1), reason: file);
      }
      expect(saved(), [on(PlainPaper.grid)]);
      // The settings have every widget drawn, so they come once all is there.
      expect(
        [
          for (final call in sent)
            if (call.method == 'save') call.arguments['file'],
        ].where((file) => file != 'schedule').last,
        'settings',
      );
    });

    start('says so when it cannot', (tester) async {
      service.markNavigationReady();
      await tester.pump(shortly);
      failsToSave = true;
      expect(await service.redraw(), isFalse);
      await tester.pump(shortly);
    });
  });
}
