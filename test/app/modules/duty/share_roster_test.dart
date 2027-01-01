import 'dart:async';

import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/roster_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_roster_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';

const _pictures = MethodChannel('com.dutyit.app/pictures');

/// The pictures the phone is handed to keep. It may not let apps [canSave], or
/// not take one.
List<Map<String, Object?>> _album(
  WidgetTester tester, {
  bool canSave = true,
  bool saves = true,
}) {
  final saved = <Map<String, Object?>>[];
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(_pictures, (call) async {
      if (call.method == 'canSave') return canSave;
      if (call.method != 'save') return null;
      saved.add((call.arguments as Map).cast());
      return saves;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(_pictures, null));
  return saved;
}

Finder _inPicture(Finder what) =>
    find.descendant(of: find.byType(RosterPicture), matching: what);

DutyRoster _shown(WidgetTester tester) =>
    tester.widget<DutyMonthGrid>(_inPicture(find.byType(DutyMonthGrid))).roster;

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(390, 1000),
  double textScale = 1,
}) async {
  await pumpDutyPage(
    tester,
    const DutyCalendarView(),
    size: size,
    textScale: textScale,
  );
  await tester.scrollUntilVisible(
    find.text('공유'),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('공유'));
  await tester.pumpAndSettle();
}

/// Presses [label] and waits for [isDone]: drawing and writing take real time.
Future<void> _press(
  WidgetTester tester,
  String label, {
  required bool Function() isDone,
}) async {
  await tester.tap(find.text(label));
  for (var i = 0; i < 200 && !isDone(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _close(WidgetTester tester) async {
  // A snack bar that is still there.
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  closeDutySpace();
}

void main() {
  testWidgets('the month is kept as a picture among the photos', (
    tester,
  ) async {
    final saved = _album(tester);
    await openDecorated();
    await _open(tester);
    expect(find.text('근무표 보내기'), findsOneWidget);
    expect(_inPicture(find.text('12월 근무')), findsOneWidget);

    await _press(tester, '이미지 저장', isDone: () => saved.isNotEmpty);
    final picture = saved.single;
    expect(picture['name'], '듀잇 2026년 12월 근무.png');
    final bytes = picture['picture']! as Uint8List;
    expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    // Three pixels to a point, whatever the screen has.
    expect(ByteData.sublistView(bytes).getUint32(16), 390 * 3);
    expect(findText('사진에 저장했어요'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('it says so when the phone did not take it', (tester) async {
    final saved = _album(tester, saves: false);
    await openDecorated();
    await _open(tester);
    await _press(tester, '이미지 저장', isDone: () => saved.isNotEmpty);
    expect(saved, hasLength(1));
    expect(findTextContaining('사진에 저장하지 못했어요'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the month is sent, also where it cannot be saved', (
    tester,
  ) async {
    _album(tester, canSave: false);
    final phone = SharingPhone(tester);
    await openDecorated();
    await _open(tester);
    expect(find.text('이미지 저장'), findsNothing);
    await _press(tester, '보내기', isDone: () => phone.files.isNotEmpty);
    final sent = phone.files.single;
    expect(sent.name, '듀잇 2026년 12월 근무.png');
    expect(sent.type, 'image/png');
    expect(sent.content.sublist(1, 4), 'PNG'.codeUnits);
    await _close(tester);
  });

  testWidgets('what lies on the calendar can be left out', (tester) async {
    _album(tester);
    await openDecorated();
    await _open(tester);
    expect(_inPicture(find.byType(DecorLayer)), findsOneWidget);
    expect(_inPicture(find.text('올해의 끝자락')), findsOneWidget);
    await tester.tap(find.text('꾸민 것도 담기'));
    await tester.pumpAndSettle();
    expect(_inPicture(find.byType(DecorLayer)), findsNothing);
    expect(_inPicture(find.byType(TapeStrip)), findsNothing);
    await _close(tester);
  });

  testWidgets('a bare calendar does not ask about that', (tester) async {
    _album(tester);
    await openDecorated(isBare: true);
    await _open(tester);
    expect(find.text('꾸민 것도 담기'), findsNothing);
    await _close(tester);
  });

  testWidgets('a calendar whose stickers are hidden is sent like that', (
    tester,
  ) async {
    _album(tester);
    final duty = await openDecorated();
    duty.decor.isClean.value = true;
    await _open(tester);
    expect(_inPicture(find.byType(DecorLayer)), findsNothing);
    await _close(tester);
  });

  testWidgets('the days that are over can be left out', (tester) async {
    _album(tester);
    await openDecorated();
    await _open(tester);
    expect(_shown(tester).typeOn(dutyDate('2026-12-07'))?.id, 'N');
    await tester.tap(find.text('지난 근무 빼기'));
    await tester.pumpAndSettle();
    expect(_shown(tester).typeOn(dutyDate('2026-12-07')), isNull);
    expect(_shown(tester).typeOn(dutyDate('2026-12-08'))?.id, 'N');
    await _close(tester);
  });

  testWidgets('it fits large text on a small phone', (tester) async {
    _album(tester);
    await openDecorated();
    await _open(tester, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.byType(RosterPicture), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a link is offered once the website has the page', (
    tester,
  ) async {
    _album(tester);
    final space = await FriendSpace.open(pages: const {'f', 'd'});
    await pumpFriends(tester);
    unawaited(
      ShareRosterSheet.show(tester.element(find.byType(DutyFriendsView))),
    );
    await tester.pumpAndSettle();
    // Whose it is, by the name friends know.
    expect(_inPicture(find.textContaining('나의 ')), findsOneWidget);
    expect(find.text('링크로 보내기'), findsNothing);

    await space.service.links.leads('https://www.dutyit.net/f/x');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('링크로 보내기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('링크로 보내기'));
    await tester.pumpAndSettle();
    expect(find.byType(ShareRosterSheet), findsNothing);
    expect(find.byType(DutyLinkSheet), findsOneWidget);
    await closeFriends(tester);
  });

  test('the picture has the duties of its month and nothing else', () async {
    final duty = await openDecorated();
    addTearDown(closeDutySpace);
    final month = DateTime.utc(2026, 12);
    final twentieth = dutyDate('2026-12-20');
    duty.store
      ..setOvertime(twentieth, 40)
      ..setWishedOff(twentieth, true);
    final roster = duty.store.roster.value;
    final shown = RosterPicture.duties(roster, month);
    expect(shown.days.keys.every((day) => day.month == 12), isTrue);
    for (final day in DutyRoster.daysOf(month)) {
      expect(shown.typeOn(day)?.id, roster.typeOn(day)?.id);
      expect(shown.dayOf(day), DutyDay(typeId: roster.typeOn(day)?.id));
    }
    expect(AppUtils.formatIsoDate(shown.firstDay!), '2026-12-01');
  });
}
