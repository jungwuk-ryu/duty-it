import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_invitation.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_months.dart';
import 'package:duty_it/app/modules/settings/widgets/calendar_apps_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

/// The line that offers to show what is in the phone's calendar, over the
/// roster and on the calendar tab.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late int openedSettings;
  late DutySpaceFixture duty;

  setUp(() {
    openedSettings = 0;
    messenger.setMockMethodCallHandler(_permissions, (call) async {
      if (call.method == 'openAppSettings') openedSettings++;
      return true;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_permissions, null);
    closeDutySpace();
  });

  final offer = findTextContaining('내 일정이 안 보이나요?');

  /// The page over a phone whose calendar may not be read yet.
  Future<void> open(
    WidgetTester tester,
    Widget page, {
    DutyRole? role = DutyRole.nurse,
    Size size = const Size(390, 844),
  }) async {
    duty = await DutySpaceFixture.open(ids: 'D D E E O O N N O O');
    duty.phoneCalendar.isAllowed = false;
    duty.store.saveSettings(DutySpaceSettings(role: role));
    await duty.space.deviceCalendar.checkAccess();
    await pumpDutyPage(tester, page, size: size);
  }

  testWidgets('brings the phone’s calendar in with one tap', (tester) async {
    await open(tester, const DutyCalendarView());
    expect(
      tester.getRect(offer).bottom,
      lessThan(tester.getRect(find.byType(DutyMonths)).top),
    );
    await tester.tap(offer);
    await tester.pumpAndSettle();
    expect(duty.phoneCalendar.asked, 1);
    expect(duty.space.deviceCalendar.isOn, isTrue);
    expect(offer, findsNothing);
    expect(findText('폰 캘린더를 이었어요'), findsOneWidget);
    // The snack bar goes by itself.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('leads on to the calendars the phone does not have', (
    tester,
  ) async {
    await open(tester, const DutyCalendarView());
    await tester.tap(offer);
    await tester.pumpAndSettle();
    await tester.tap(find.text('다른 캘린더 잇기'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarAppsSheet), findsOneWidget);
    expect(findText('폰 캘린더를 이었어요'), findsNothing);
  });

  testWidgets('takes a no for an answer', (tester) async {
    await open(tester, const DutyCalendarView());
    duty.phoneCalendar.willAllow = false;
    await tester.tap(offer);
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    expect(duty.store.hidesPhoneOffer.value, isTrue);
    // They have just said it. The settings are no place to say it again.
    expect(openedSettings, 0);
    // The choice to see it stays: a yes in the settings is all it takes.
    expect(duty.settings.includeDeviceEvents.value, isTrue);
  });

  testWidgets('leads to the settings where the system asks no more', (
    tester,
  ) async {
    await open(tester, const DutyCalendarView());
    duty.phoneCalendar
      ..willAllow = false
      ..asked = 1;
    await tester.tap(offer);
    await tester.pumpAndSettle();
    expect(openedSettings, 1);
  });

  testWidgets('goes for good once sent away', (tester) async {
    await open(tester, const DutyCalendarView());
    await tester.tap(find.byTooltip('다시 보지 않기'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    expect(duty.phoneCalendar.asked, 0);
    expect(duty.store.box.read<bool>('local/hidesPhoneOffer'), isTrue);
  });

  testWidgets('stays away once it was passed over for three days', (
    tester,
  ) async {
    const key = 'local/phoneOfferDays';
    await open(tester, const DutyCalendarView());
    final today = duty.store.box.read<List<dynamic>>(key)!;
    expect(today, hasLength(1));
    // Another look on the same day is none.
    await pumpDutyPage(tester, const SizedBox());
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(duty.store.box.read<List<dynamic>>(key), today);

    duty.store.box.writeInMemory(key, ['2026-01-02', ...today]);
    duty.store.onInit();
    expect(duty.store.hidesPhoneOffer.value, isFalse);

    duty.store.box.writeInMemory(key, ['2026-01-01', '2026-01-02', ...today]);
    await tester.pumpAndSettle();
    // Not from under the finger.
    expect(offer, findsOneWidget);
    duty.store.onInit();
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
  });

  testWidgets('makes way for the brush', (tester) async {
    await open(tester, const DutyCalendarView());
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    duty.space.stopPainting();
    await tester.pumpAndSettle();
    expect(offer, findsOneWidget);
  });

  testWidgets('is not for those who turned it off', (tester) async {
    await open(tester, const DutyCalendarView());
    duty.settings.includeDeviceEvents.value = false;
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
  });

  testWidgets('is not there once the calendar may be read', (tester) async {
    duty = await DutySpaceFixture.open(ids: 'D D E E');
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.byType(CalendarLine), findsNothing);
  });

  for (final size in const [Size(700, 1000), Size(1180, 820)]) {
    testWidgets('has a place in a window of $size', (tester) async {
      await open(tester, const DutyCalendarView(), size: size);
      expect(tester.takeException(), isNull);
      expect(offer, findsOneWidget);
    });
  }

  testWidgets('has room for the largest text', (tester) async {
    duty = await DutySpaceFixture.open();
    duty.phoneCalendar.isAllowed = false;
    await duty.space.deviceCalendar.checkAccess();
    await pumpDutyPage(tester, const DutyCalendarView(), textScale: 3);
    expect(tester.takeException(), isNull);
    expect(offer, findsOneWidget);
  });

  group('on the calendar tab', () {
    const page = Column(children: [DutyInvitation()]);

    testWidgets('waits for the question about the roster', (tester) async {
      await open(tester, page, role: null);
      expect(findTextContaining('병원에서 일하세요?'), findsOneWidget);
      expect(offer, findsNothing);
      await tester.tap(find.byTooltip('다시 보지 않기'));
      await tester.pumpAndSettle();
      expect(offer, findsOneWidget);
    });

    testWidgets('is there for a student as well', (tester) async {
      await open(tester, page, role: DutyRole.student);
      expect(offer, findsOneWidget);
    });
  });
}
