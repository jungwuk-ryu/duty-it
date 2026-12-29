import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/views/assistant_view.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_composer.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

const _question = '이번 달 나이트 며칠이야?';

/// A server that can read a roster, with one answer so far.
class _Server implements AssistantBackend {
  _Server(this.part, {this.dutyAccess = true});

  /// Null while nothing was talked about yet.
  final TurnPart? part;
  final bool? dutyAccess;
  final asked = <String>[];

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async => RequestSuccess(
    AssistantStatus(
      available: true,
      quota: const AssistantQuota(limit: 30, used: 1, remaining: 29),
      dutyAccess: dutyAccess,
    ),
  );

  @override
  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  }) async => RequestSuccess(
    AssistantHistoryPage(
      items: [
        if (part case final part?)
          AssistantHistoryItem(
            turnId: 1,
            clientMessageId: 'c-1',
            userText: _question,
            status: 'COMPLETED',
            parts: [part],
            createdAt: DateTime(2026, 12, 8, 12),
          ),
      ],
      hasMore: false,
    ),
  );

  @override
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) {
    asked.add(text);
    return StreamController<AssistantStreamEvent>().stream;
  }

  @override
  Stream<AssistantStreamEvent> follow(int turnId) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

const _import = WidgetPart({
  'v': 1,
  'id': 'w_import',
  'root': {'type': 'duty_import'},
}, '근무표 사진 한 장으로 넣을 수 있어요');

/// What the chat does with the roster.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DutySpaceFixture duty;
  FakeDutyApi? account;

  Future<void> moments(WidgetTester tester, [int count = 10]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Opens the chat over the calendar. The page that brings duties in stands
  /// for one that finds a night on the 9th.
  Future<void> open(WidgetTester tester, _Server server) async {
    duty = await DutySpaceFixture.open(
      account: (now) => account = FakeDutyApi(now: now),
    );
    Get.put(
      AssistantService(
        currentUid: () => 'nurse',
        authChanges: const Stream.empty(),
        backend: server,
        applyEffect: (_) {},
        openLogin: () async {},
        openChat: (_) async {},
      ),
      permanent: true,
    );
    await pumpDutyPage(
      tester,
      const Text('달력'),
      routes: [
        GetPage<void>(
          name: Routes.DUTY_IMPORT,
          page: () => Scaffold(
            body: TextButton(
              onPressed: () {
                final visit = Get.arguments as ImportVisit;
                expect(visit.source, ImportSource.photo);
                final day = dutyDate('2026-12-09');
                duty.store.setDuties({day: 'N'});
                visit.result = (
                  before: {day: null},
                  left: 0,
                  month: DateTime.utc(2026, 12),
                );
                Get.back<void>();
              },
              child: const Text('옮기기'),
            ),
          ),
        ),
      ],
    );
    unawaited(
      Navigator.of(tester.element(find.text('달력')))
          .push(MaterialPageRoute<void>(builder: (_) => const AssistantView())),
    );
    await moments(tester);
  }

  /// Leaves with everything that would go on by itself.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    duty.sync.onClose();
    await Get.delete<AssistantService>(force: true);
    await tester.pump(const Duration(seconds: 10));
    closeDutySpace();
  }

  testWidgets('tells a nurse that the roster can be asked about', (
    tester,
  ) async {
    await open(tester, _Server(null));
    expect(findTextContaining('근무표를 세고'), findsNothing);
    expect(findText('채용과 행사, 공부를 물어봐요'), findsOneWidget);

    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await moments(tester);
    expect(findTextContaining('근무표를 세고'), findsOneWidget);
    expect(findText('근무표와 행사, 공부를 물어봐요'), findsOneWidget);
    expect(find.text(ChatComposer.dutyHints.first), findsOneWidget);
    await close(tester);
  });

  testWidgets('offers no roster where the server cannot read one', (
    tester,
  ) async {
    await open(tester, _Server(null, dutyAccess: null));
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await moments(tester);
    expect(findTextContaining('근무표를 세고'), findsNothing);
    expect(findText('채용과 행사, 공부를 물어봐요'), findsOneWidget);
    await close(tester);
  });

  testWidgets('opens the calendar where the days off begin', (tester) async {
    await open(
      tester,
      _Server(
        const WidgetPart({
          'v': 1,
          'id': 'w_off',
          'title': '3일 쉬어요',
          'root': {
            'type': 'days_off',
            'from': '2027-01-04',
            'to': '2027-01-06',
            'days': 3,
            'today': '2026-12-08',
            'strip': [
              {'date': '2027-01-04', 'letter': 'O', 'kind': 'OFF'},
              {'date': '2027-01-05', 'letter': 'O', 'kind': 'OFF'},
              {'date': '2027-01-06', 'letter': 'O', 'kind': 'OFF'},
            ],
          },
        }, '1월 4일부터 1월 6일까지 3일 쉬어요'),
      ),
    );
    expect(findText('1월 4–6일'), findsOneWidget);
    await tester.tap(find.text('달력에서 보기'));
    await moments(tester);
    expect(find.byType(AssistantView), findsNothing);
    expect(duty.tabs.opened, [MainViewController.calendar]);
    expect(duty.calendar.selectedDay, DateTime.utc(2027, 1, 4));
    await close(tester);
  });

  testWidgets('brings a roster in and asks the same again, without leaving', (
    tester,
  ) async {
    final server = _Server(_import);
    await open(tester, server);
    final held = account!.holdsBack = Completer();
    await tester.tap(find.text('근무표 넣기'));
    await moments(tester);
    await tester.tap(find.text('옮기기'));
    await moments(tester, 5);
    expect(server.asked, isEmpty, reason: 'the roster goes first');
    held.complete();
    await moments(tester, 5);
    expect(find.byType(AssistantView), findsOneWidget);
    expect(duty.tabs.opened, isEmpty);
    expect(findText('1칸을 옮겼어요'), findsOneWidget);
    expect(
      account!.account.of('dutyDays')['2026-12-09'],
      isNotNull,
      reason: 'the server is asked of what it was sent',
    );
    expect(server.asked, [_question]);

    await tester.tap(find.text('되돌리기'));
    await moments(tester, 3);
    expect(duty.dutyOn('2026-12-09'), isNull);
    expect(findText('옮기기 전으로 되돌렸어요'), findsOneWidget);
    await close(tester);
  });

  testWidgets('asks nothing when no roster was brought in', (tester) async {
    final server = _Server(_import);
    await open(tester, server);
    await tester.tap(find.text('근무표 넣기'));
    await moments(tester);
    Get.back<void>();
    await moments(tester);
    expect(find.byType(AssistantView), findsOneWidget);
    expect(server.asked, isEmpty);
    await close(tester);
  });

  testWidgets('waits for the roster only where the server can read one', (
    tester,
  ) async {
    final server = _Server(const TextPart('6번이에요.'), dutyAccess: null);
    await open(tester, server);
    duty.store.setDuties({dutyDate('2026-12-09'): 'N'});
    account!.holdsBack = Completer();
    await tester.enterText(find.byType(TextField), '내일 근무 뭐야?');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    await tester.pump();
    expect(server.asked, ['내일 근무 뭐야?']);
    account!.holdsBack!.complete();
    await close(tester);
  });
}
