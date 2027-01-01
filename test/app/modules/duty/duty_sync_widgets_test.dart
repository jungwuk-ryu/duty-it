import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/account/widgets/signed_in_devices.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_settings_group.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_merge_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/outage_sheet.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

/// What an account holds before this phone meets it.
Map<String, dynamic> _day(String? typeId) => {
  'typeId': typeId,
  'overtimeMinutes': null,
  'mealSkipped': false,
  'wishedOff': false,
  'callOuts': <dynamic>[],
};

/// Another phone of the account puts [duties] in at [now].
void _elsewhere(
  FakeDutyApi api,
  Map<String, String?> duties, {
  required DateTime now,
}) => api.account.sync(7, {
  'cursor': null,
  'sentAt': now.millisecondsSinceEpoch,
  'changes': {
    'dutyDays': [
      for (final MapEntry(key: day, value: typeId) in duties.entries)
        {
          'key': day,
          'changedAt': now.millisecondsSinceEpoch,
          'value': _day(typeId),
          'changedFields': ['typeId'],
        },
    ],
  },
}, now: now.millisecondsSinceEpoch);

/// Somebody applied for the job [id].
bool Function(DutyRecords) _apply(String id) =>
    (records) => records.edit(DutyCollection.applications, id, {
      'appliedOn': '2026-12-01',
    }, initial: const {});

bool _countDown(DutyRecords records) => records.edit(
  DutyCollection.dDays,
  'main',
  {'date': '2027-01-20', 'name': '강릉 여행', 'image': null},
  initial: const {},
);

/// Room for the whole pill in the bar: the letters of the test font are wide.
const _wide = Size(640, 900);

void main() {
  late FakeDutyApi api;
  tearDown(closeDutySpace);

  Future<DutySpaceFixture> open({
    String ids = 'D D E E O O N N O',
    Map<String, String?> account = const {},
    String? uid = 'A',
  }) => DutySpaceFixture.open(
    ids: ids,
    account: (now) {
      api = FakeDutyApi(now: now)..uid = uid;
      if (account.isNotEmpty) {
        _elsewhere(api, account, now: now().subtract(const Duration(days: 1)));
      }
      return api;
    },
  );

  /// Lets a lost connection be noticed: the second try looks for the reason.
  Future<void> lose(WidgetTester tester) async {
    api.trouble = FakeDutyApi.fail(503);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  group('a lost connection', () {
    testWidgets('is told in the bar, and what goes on in a sheet', (
      tester,
    ) async {
      final fixture = await open();
      await pumpDutyPage(tester, const DutyCalendarView(), size: _wide);
      expect(find.byType(DutySyncChip), findsNothing);

      fixture.store.setDuties({dutyDate('2026-12-20'): 'D'});
      await lose(tester);
      expect(find.text('오프라인 · 보낼 것 1'), findsOneWidget);

      await tester.tap(find.byType(DutySyncChip));
      await tester.pumpAndSettle();
      expect(findText('인터넷이 끊겼어요'), findsOneWidget);
      expect(findText('바꾼 것 1개는 연결되면 바로 보내요'), findsOneWidget);
      expect(find.text('연결이 끊겨도 로그아웃되지 않아요.'), findsOneWidget);

      await tester.tap(find.text('다시 연결해 보기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('아직 연결되지 않아요'), findsOneWidget);

      api.trouble = null;
      await tester.tap(find.text('다시 연결해 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(OutageSheet), findsNothing);
      expect(find.byType(DutySyncChip), findsNothing);
      expect(findText('연결됐어요 · 기다리던 1개를 보냈어요'), findsOneWidget);
      expect(api.account.of('dutyDays')['2026-12-20']?['typeId'], 'D');
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });

    testWidgets('says that we are on it only where we wrote so', (
      tester,
    ) async {
      final fixture = await open();
      fixture.outage = const ServerOutage.server();
      await pumpDutyPage(tester, const DutyRecordsView(), size: _wide);
      fixture.store.setDuties({dutyDate('2026-12-20'): 'D'});
      await lose(tester);
      expect(find.text('서버 연결 안 됨 · 보낼 것 1'), findsOneWidget);

      fixture.sync.outage.value = ServerOutage.server(
        title: '저장 장치를 바꾸고 있어요',
        until: dutyTime('2026-12-09 03:00'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('서버 복구 중 · 보낼 것 1'));
      await tester.pumpAndSettle();
      expect(findText('듀잇 서버를 고치고 있어요'), findsOneWidget);
      expect(findText('저장 장치를 바꾸고 있어요'), findsOneWidget);
      expect(find.text('내일 03:00까지 끝낼 예정이에요'), findsOneWidget);
      fixture.sync.onClose();
    });

    testWidgets('that ends by itself closes the sheet', (tester) async {
      final fixture = await open();
      await pumpDutyPage(tester, const DutyCalendarView());
      fixture.store.setDuties({dutyDate('2026-12-20'): 'D'});
      await lose(tester);
      await tester.tap(find.byType(DutySyncChip));
      await tester.pumpAndSettle();
      expect(find.byType(OutageSheet), findsOneWidget);
      api.trouble = null;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.byType(OutageSheet), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });
  });

  group('two rosters', () {
    testWidgets('are put together as shown, and taken apart again', (
      tester,
    ) async {
      final fixture = await open(
        account: {'2026-12-02': 'N', '2026-12-20': 'E', '2026-12-21': 'E'},
      );
      await pumpDutyPage(tester, const DutyCalendarView());
      expect(fixture.sync.status.value, DutySyncStatus.undecided);
      expect(findText('계정에도 근무표가 있어요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 7));

      await tester.tap(find.byType(DutySyncChip));
      await tester.pumpAndSettle();
      expect(find.byType(DutyMergeSheet), findsOneWidget);
      expect(
        findText('빈 날은 서로 채워요. 둘 다 있는 12월 2일은 이 기기 것을 둬요.'),
        findsOneWidget,
      );
      await tester.tap(find.text('이 기기 것'));
      await tester.pumpAndSettle();
      expect(findText('계정에 다르게 적힌 3일은 빠져요.'), findsOneWidget);
      await tester.tap(find.text('계정 것'));
      await tester.pumpAndSettle();
      expect(findText('이 기기에 다르게 적힌 9일은 빠져요.'), findsOneWidget);
      // Nothing has happened yet.
      expect(fixture.dutyOn('2026-12-20'), isNull);

      await tester.tap(find.text('합치기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이대로 저장하기'));
      await tester.pumpAndSettle();
      expect(fixture.dutyOn('2026-12-02'), 'D');
      expect(fixture.dutyOn('2026-12-20'), 'E');
      expect(findText('근무표를 하나로 합쳤어요'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(fixture.dutyOn('2026-12-20'), isNull);
      expect(fixture.sync.status.value, DutySyncStatus.undecided);
      expect(api.account.of('dutyDays')['2026-12-01'], isNull);
      fixture.sync.onClose();
      await tester.pumpAndSettle(const Duration(seconds: 7));
    });

    testWidgets('of two accounts are never mixed unasked', (tester) async {
      final fixture = await open();
      await pumpDutyPage(tester, const DutyCalendarView());
      expect(fixture.sync.status.value, DutySyncStatus.saved);
      api.uid = 'B';
      fixture.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(findText('이 기기에 다른 계정의 근무표가 있어요'), findsOneWidget);
      await tester.tap(find.text('고르기'));
      await tester.pumpAndSettle();
      expect(find.text('다른 계정의 근무표가 있어요'), findsOneWidget);
      expect(find.text('합치기'), findsNothing);
      expect(findText('빈 달력으로 시작해요. 이전 계정에 저장된 것은 그대로예요.'), findsOneWidget);
      await tester.tap(find.text('가져오기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이대로 저장하기'));
      await tester.pumpAndSettle();
      expect(findText('이 계정으로 가져왔어요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 8));
      expect(api.account.of('dutyDays')['2026-12-01']?['typeId'], 'D');
      expect(fixture.sync.status.value, DutySyncStatus.saved);
    });

    testWidgets('and what else another account was used for is named', (
      tester,
    ) async {
      final fixture = await open();
      fixture.store.edit(_apply('1'));
      await pumpDutyPage(tester, const DutyCalendarView(), size: _wide);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(fixture.sync.status.value, DutySyncStatus.saved);
      // The last thing A did never got there.
      api.trouble = FakeDutyApi.fail(503);
      fixture.store
        ..edit(_apply('2'))
        ..edit(_countDown);
      await tester.pump(const Duration(seconds: 2));
      api
        ..trouble = null
        ..uid = 'B';
      fixture.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle(const Duration(seconds: 7));
      await tester.tap(find.text('다른 계정 기록이 있어요'));
      await tester.pumpAndSettle();
      expect(
        findText('빈 달력으로 시작해요. 지원한 2곳과 디데이도 이 기기에서 빠져요. 이 기기에만 있는 2개는 사라져요.'),
        findsOneWidget,
      );
      await tester.tap(find.text('가져오기'));
      await tester.pumpAndSettle();
      expect(
        findText('이 기기에 있던 근무표를 이 계정에도 저장해요. 지원한 2곳과 디데이도 함께 저장해요.'),
        findsOneWidget,
      );
      await tester.tap(find.text('새로 시작하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이대로 저장하기'));
      await tester.pumpAndSettle();
      expect(findText('빈 달력으로 시작해요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 8));
      expect(api.account.of('dutyDays'), isEmpty);
      expect(api.account.of('jobApplications'), isEmpty);
      expect(api.account.of('dDays'), isEmpty);
    });

    testWidgets('need not be there for a student to be asked', (tester) async {
      // Applied for a job as A, while the server kept nothing yet.
      final fixture = await open(ids: '', uid: null);
      fixture.store
        ..saveSettings(const DutySpaceSettings(role: DutyRole.student))
        ..edit(_apply('1'))
        ..records.noteKeeper('A');
      await pumpDutyPage(
        tester,
        const SingleChildScrollView(child: DutySettingsGroup()),
      );
      expect(findText('저장과 동기화'), findsNothing);
      api.uid = 'B';
      fixture.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(findText('이 기기에 다른 계정에서 쓰던 기록이 있어요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 7));

      expect(findText('이 기기와 계정이 서로 달라요'), findsOneWidget);
      await tester.tap(findText('저장과 동기화'));
      await tester.pumpAndSettle();
      expect(find.text('다른 계정에서 쓰던 기록이 있어요'), findsOneWidget);
      expect(find.byType(DutyMonthGrid), findsNothing);
      expect(
        findText('지원한 1곳은 이 기기에서 빠져요. 이 기기에만 있는 1개는 사라져요.'),
        findsOneWidget,
      );
      await tester.tap(find.text('가져오기'));
      await tester.pumpAndSettle();
      expect(findText('지원한 1곳을 이 계정에도 저장해요.'), findsOneWidget);
      await tester.tap(find.text('이대로 저장하기'));
      await tester.pumpAndSettle();
      expect(findText('이 계정으로 가져왔어요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 8));
      expect(api.account.of('jobApplications').keys, ['1']);
      expect(findText('저장과 동기화'), findsNothing);
    });

    testWidgets('show the months that differ', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(account: {'2027-01-03': 'N'});
      await pumpDutyPage(tester, const DutyCalendarView());
      await tester.pumpAndSettle(const Duration(seconds: 7));
      await tester.tap(find.byType(DutySyncChip));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('저장될 12월, 근무 6일, 쉬는 날 3일'), findsOneWidget);
      await tester.tap(find.byTooltip('다음 달'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('저장될 1월, 근무 1일, 쉬는 날 0일'), findsOneWidget);
      await tester.tap(find.text('이 기기 것'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('저장될 1월, 근무 0일, 쉬는 날 0일'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('news', () {
    testWidgets('of a later change elsewhere can be taken back', (
      tester,
    ) async {
      final fixture = await open();
      await pumpDutyPage(tester, const DutyCalendarView());
      api.trouble = FakeDutyApi.fail(503);
      fixture.store.setDuties({
        dutyDate('2026-12-26'): 'D',
        dutyDate('2026-12-27'): 'D',
      });
      await tester.pump(const Duration(seconds: 1));
      fixture.now = fixture.now.add(const Duration(minutes: 5));
      _elsewhere(api, {
        '2026-12-26': 'N',
        '2026-12-27': 'N',
      }, now: fixture.now.subtract(const Duration(hours: 9)));
      api.trouble = null;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(fixture.dutyOn('2026-12-26'), 'N');
      expect(findTextContaining('12월 26–27일은 나중에 고친'), findsOneWidget);

      fixture.now = fixture.now.add(const Duration(minutes: 1));
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(fixture.dutyOn('2026-12-26'), 'D');
      await tester.pumpAndSettle(const Duration(seconds: 8));
      expect(api.account.of('dutyDays')['2026-12-27']?['typeId'], 'D');
    });

    testWidgets('of the connection stays in the duty space', (tester) async {
      final fixture = await open();
      fixture.tabs.isInDutySpace = false;
      await pumpDutyPage(tester, const SizedBox());
      fixture.sync.onNews!(const DutyReconnected(3));
      await tester.pumpAndSettle();
      expect(findTextContaining('연결됐어요'), findsNothing);
      fixture.sync.onNews!(const DutyRosterArrived());
      await tester.pumpAndSettle();
      expect(findText('계정에 저장해 둔 근무표를 가져왔어요'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });
  });

  group('the settings', () {
    Future<void> pumpSettings(WidgetTester tester) => pumpDutyPage(
      tester,
      const SingleChildScrollView(child: DutySettingsGroup()),
    );
    Future<DutySpaceFixture> nurse({String? uid = 'A'}) async {
      final fixture = await open(uid: uid);
      fixture.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      return fixture;
    }

    testWidgets('say how saving stands and what goes where', (tester) async {
      final fixture = await nurse();
      api.devices = [
        SignedInDevice(
          id: 2,
          name: 'iPad Air',
          isTablet: true,
          isCurrent: false,
          openedAt: dutyTime('2026-12-07 08:00'),
        ),
        SignedInDevice(
          id: 1,
          name: 'iPhone 17e',
          isTablet: false,
          isCurrent: true,
          openedAt: dutyTime('2026-12-08 11:00'),
        ),
      ];
      await pumpSettings(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(fixture.sync.status.value, DutySyncStatus.saved);
      expect(findText('모두 저장했어요'), findsOneWidget);
      await tapDown(tester, find.text('저장과 동기화'));
      expect(find.byType(DutySyncSheet), findsOneWidget);
      expect(find.text('계정에 저장해요'), findsOneWidget);
      expect(find.text('이 기기에만 둬요'), findsOneWidget);
      expect(findText('이 기기 · 지금 쓰고 있어요'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('iPhone 17e')).dy,
        lessThan(tester.getTopLeft(find.text('iPad Air')).dy),
      );
    });

    testWidgets('tell a guest what signing in brings', (tester) async {
      await nurse(uid: null);
      await pumpSettings(tester);
      expect(findText('지금은 이 기기에만 있어요'), findsOneWidget);
      await tapDown(tester, find.text('저장과 동기화'));
      expect(find.text('로그인하면 계정에도 저장해요'), findsOneWidget);
      expect(find.text('로그인하기'), findsOneWidget);
      expect(find.byType(SignedInDevices), findsNothing);
    });

    testWidgets('lead straight to a merge that waits', (tester) async {
      await nurse();
      _elsewhere(api, {'2026-12-20': 'N'}, now: api.now());
      await pumpSettings(tester);
      await tester.pumpAndSettle(const Duration(seconds: 7));
      await tapDown(tester, findText('이 기기와 계정이 서로 달라요'));
      expect(find.byType(DutyMergeSheet), findsOneWidget);
    });

    testWidgets('leave saving out while there is none', (tester) async {
      final fixture = await nurse();
      api
        ..knowsDevices = false
        ..isSignedInAsDevice = false;
      await pumpSettings(tester);
      await tester.pumpAndSettle();
      expect(fixture.sync.status.value, DutySyncStatus.off);
      expect(find.text('급여 기준'), findsOneWidget);
      expect(find.text('저장과 동기화'), findsNothing);
    });
  });

  group('signed-in devices', () {
    Future<void> pump(WidgetTester tester) => pumpDutyPage(
      tester,
      SingleChildScrollView(
        child: SignedInDevices(clock: () => DateTime.utc(2026, 12, 8, 3)),
      ),
    );
    SignedInDevice device(
      int id,
      String name,
      String openedAt, {
      String? signedInAt,
      String? appVersion,
    }) => SignedInDevice(
      id: id,
      name: name,
      isTablet: false,
      isCurrent: id == 1,
      openedAt: dutyTime(openedAt),
      signedInAt: signedInAt == null ? null : dutyTime(signedInAt),
      appVersion: appVersion,
    );

    testWidgets('are listed with when they were last opened', (tester) async {
      await open();
      api.devices = [
        device(5, '작년 폰', '2025-11-03 10:00'),
        device(4, '오래된 폰', '2026-11-03 10:00'),
        device(1, '내 폰', '2026-12-08 08:00'),
        device(3, '남의 폰', '2026-12-07 23:08'),
        device(2, '집 폰', '2026-12-08 01:00'),
        device(6, '옆 폰', '2026-12-08 11:48'),
        device(7, '방금 폰', '2026-12-08 11:57'),
      ];
      await pump(tester);
      for (final text in [
        '이 기기 · 지금 쓰고 있어요',
        '방금 열었어요',
        '12분 전에 열었어요',
        '오늘 01:00에 열었어요',
        '어제 23:08에 열었어요',
        '11월 3일 10:00에 열었어요',
        '2025년 11월 3일 10:00에 열었어요',
      ]) {
        expect(findText(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('tell since when they are signed in, where that is known', (
      tester,
    ) async {
      await open();
      api.devices = [
        device(
          1,
          '내 폰',
          '2026-12-08 08:00',
          signedInAt: '2026-12-01 09:00',
          appVersion: '1.8.0',
        ),
        device(2, '집 폰', '2026-12-08 01:00', signedInAt: '2025-11-03 10:00'),
        device(3, '옛 폰', '2026-12-08 02:00', appVersion: '1.7.0'),
      ];
      await pump(tester);
      for (final text in [
        '이 기기 · 지금 쓰고 있어요\n12월 1일에 로그인 · 버전 1.8.0',
        '오늘 01:00에 열었어요\n2025년 11월 3일에 로그인',
        '오늘 02:00에 열었어요\n버전 1.7.0',
      ]) {
        expect(findText(text), findsOneWidget, reason: text);
      }
    });

    test('are read as the server tells them', () {
      final told = {
        'id': 12,
        'name': 'iPhone 16',
        'platform': 'IPHONE',
        'openedAt': '2026-12-26T08:10:00',
        'current': false,
        'diaryOpen': false,
      };
      final before = SignedInDevice.fromJson(told);
      expect(before.openedAt, dutyTime('2026-12-26 08:10'));
      expect(before.signedInAt, isNull);
      final now = SignedInDevice.fromJson({
        ...told,
        'signedInAt': '2026-12-01T09:00:00',
        'appVersion': '1.8.0',
      });
      expect(now.signedInAt, dutyTime('2026-12-01 09:00'));
      expect(now.appVersion, '1.8.0');
    });

    testWidgets('are signed out one by one, once asked', (tester) async {
      await open();
      api.devices = [
        device(1, '내 폰', '2026-12-08 08:00'),
        device(2, '집 폰', '2026-12-08 01:00'),
      ];
      await pump(tester);
      await tester.tap(find.text('로그아웃'));
      await tester.pumpAndSettle();
      expect(findText('집 폰에서 로그아웃할까요?'), findsOneWidget);
      expect(api.signedOut, isEmpty);

      api.trouble = FakeDutyApi.fail(503);
      await tester.tap(find.text('로그아웃').last);
      await tester.pumpAndSettle(const Duration(seconds: 4));
      expect(findText('집 폰에서 로그아웃할까요?'), findsOneWidget);

      api.trouble = null;
      await tester.tap(find.text('로그아웃').last);
      await tester.pumpAndSettle();
      expect(api.signedOut, [2]);
      expect(find.text('집 폰'), findsNothing);
      expect(find.text('내 폰'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });

    testWidgets('can be asked for again', (tester) async {
      final fixture = await open();
      api.trouble = FakeDutyApi.fail(503);
      await pump(tester);
      expect(findText('지금 쓰고 있어요'), findsOneWidget);
      api
        ..trouble = null
        ..devices = [device(1, '내 폰', '2026-12-08 08:00')];
      await tester.tap(find.text('다른 기기를 불러오지 못했어요'));
      await tester.pumpAndSettle();
      expect(find.text('내 폰'), findsOneWidget);
      fixture.sync.onClose();
    });
  });

  testWidgets('the sheets fit large text on a small phone', (tester) async {
    final fixture = await open(account: {'2026-12-02': 'N', '2026-12-20': 'E'});
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(320, 568),
      textScale: 2,
      isDark: true,
    );
    final context = tester.element(find.byType(DutyCalendarView));
    DutyMergeSheet.show(context);
    await tester.pumpAndSettle();
    expect(find.byType(DutyMergeSheet), findsOneWidget);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    fixture.sync.outage.value = const ServerOutage.offline();
    OutageSheet.show(context);
    await tester.pumpAndSettle();
    expect(find.byType(OutageSheet), findsOneWidget);
    fixture.sync.outage.value = null;
    await tester.pumpAndSettle();
    fixture.sync.meeting.value = null;
    fixture.sync.status.value = DutySyncStatus.saved;
    DutySyncSheet.show(context);
    await tester.pumpAndSettle();
    expect(find.byType(DutySyncSheet), findsOneWidget);
    fixture.sync.onClose();
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  test('the end of a repair is told by its day', () {
    final now = dutyTime('2026-12-08 22:00');
    expect(
      DutySyncWords.until(dutyTime('2026-12-08 23:30'), now),
      '오늘 23:30까지',
    );
    expect(
      DutySyncWords.until(dutyTime('2026-12-10 03:00'), now),
      '12월 10일 03:00까지',
    );
  });
}
