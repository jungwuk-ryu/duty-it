import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/together_widget_preview.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_together.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

const _channel = MethodChannel('test/together_widgets');

/// The days off with friends on their way to the widget.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late FriendSpace space;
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
  });

  /// What the widget was given, one after the other.
  List<Map<String, dynamic>> saved() => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == 'together')
        jsonDecode(call.arguments['text'] as String) as Map<String, dynamic>,
  ];

  List<String> days(Map<String, dynamic> file) => [
    for (final day in (file['days'] as List).cast<Map<String, dynamic>>())
      '${day['day']} ${day['text']}'.substring(5),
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

  void start(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    List<String> names = const ['김서연', '박지우'],
  }) => testWidgets(name, (tester) async {
    space = await FriendSpace.open(names: names);
    await serve();
    await tester.pump();
    await body(tester);
    closeDutySpace();
  });

  const shortly = Duration(milliseconds: 501);

  start('is handed over with everybody who is off as well', (tester) async {
    service.markNavigationReady();
    await tester.pump();
    expect(days(saved().single), [
      '12-09 김서연님과 같이\u00A0쉬어요',
      '12-13 김서연 · 박지우님과 같이\u00A0쉬어요',
      '12-20 김서연님과 같이\u00A0쉬어요',
      '12-21 박지우님과 같이\u00A0쉬어요',
    ]);
  });

  start('is handed over again when the widgets are to be drawn anew', (
    tester,
  ) async {
    service.markNavigationReady();
    await tester.pump();
    sent.clear();
    unawaited(service.redraw());
    await tester.pump();
    expect(saved(), hasLength(1));
  });

  start('follows both rosters', (tester) async {
    service.markNavigationReady();
    await tester.pump();
    sent.clear();
    space.duty.store.setDuties({dutyDate('2026-12-09'): 'D'});
    await tester.pump(shortly);
    expect(days(saved().single).first, '12-13 김서연 · 박지우님과 같이\u00A0쉬어요');

    space.people['김서연']!.works('2026-12-13', 'E');
    await space.service.refresh();
    await tester.pump(shortly);
    expect(saved(), hasLength(2));
    expect(days(saved().last).first, '12-13 박지우님과 같이\u00A0쉬어요');

    // Nothing new, nothing sent.
    await space.service.refresh();
    await tester.pump(shortly);
    expect(saved(), hasLength(2));
  });

  start('goes with the account', (tester) async {
    service.markNavigationReady();
    await tester.pump();
    await service.clear();
    expect(saved().last, jsonDecode(jsonEncode(WidgetTogether.nobody)));
    expect(
      jsonEncode(saved().last),
      isNot(anyOf(contains('서연'), contains('지우'))),
    );
  });

  start('comes back for whoever signs in', (tester) async {
    service.markNavigationReady();
    await tester.pump();
    sent.clear();
    auth.signInAs('B');
    await tester.pump(shortly);
    // Taken down first, whoever it is.
    expect(saved().first['days'], isEmpty);
    expect(days(saved().last), hasLength(4));
  });

  start('says so while there is nobody', (tester) async {
    service.markNavigationReady();
    await tester.pump();
    expect(saved().single['title'], '친구를 추가해 주세요');
  }, names: const []);

  testWidgets('is not made where there are no friends at all', (tester) async {
    final duty = await DutySpaceFixture.open(ids: 'O O O');
    await serve();
    service.markNavigationReady();
    await tester.pump();
    expect(saved(), isEmpty);
    expect(duty.store.hasDuties, isTrue);
    expect(service.hasFriends, isFalse);
    expect(SettingsViewController().homeWidgetNames, '내 근무, 내 일정, 새 공고');
    closeDutySpace();
  });

  start('a tap leads to everybody', (tester) async {
    await pumpFriends(tester);
    space.duty.space.friends.open(FriendScope.ward);
    service
      ..markNavigationReady()
      ..handleLink(Uri.parse('dutyit://together?from=together_small'));
    await tester.pumpAndSettle();
    expect(space.duty.tabs.opened.last, MainViewController.dutyFriends);
    expect(space.duty.space.friends.scope.value, FriendScope.everyone);
    await closeFriends(tester);
  });

  start('has its place among the widgets', (tester) async {
    space.duty.store.saveSettings(
      const DutySpaceSettings(role: DutyRole.nurse),
    );
    expect(
      SettingsViewController().homeWidgetNames,
      '내 근무, 디데이, 같이 쉬는 날, 내 일정, 새 공고',
    );
    await pumpDutyPage(
      tester,
      const HomeWidgetSettingsView(),
      size: const Size(390, 2200),
    );
    Finder shown(String text) => find.descendant(
      of: find.byType(TogetherWidgetPreview),
      matching: findText(text),
    );
    expect(shown('9'), findsOneWidget);
    expect(shown('내일 · 수요일'), findsOneWidget);
    expect(shown('김서연님과 같이 쉬어요'), findsOneWidget);

    service.hidesNames.value = true;
    await tester.pump();
    expect(shown('김서연님과 같이 쉬어요'), findsNothing);
    expect(shown('친구와 같이 쉬어요'), findsOneWidget);
    await closeFriends(tester);
  });
}
