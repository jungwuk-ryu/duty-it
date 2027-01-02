import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_entry.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/glass.dart';

class _Server implements AssistantBackend {
  bool here = true;

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async => RequestSuccess(
    AssistantStatus(
      available: here,
      code: here ? null : 'ASSISTANT_UNAVAILABLE',
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late _Server server;
  late List<AssistantVisit?> opened;

  setUp(() {
    Get.testMode = true;
    server = _Server();
    opened = [];
  });

  tearDown(() async {
    await Get.delete<AssistantService>(force: true);
    Get.reset();
  });

  AssistantService register() => Get.put(
    AssistantService(
      currentUid: () => 'nurse',
      authChanges: const Stream.empty(),
      backend: server,
      applyEffect: (_) {},
      openLogin: () async {},
      openChat: (visit) async => opened.add(visit),
    ),
    permanent: true,
  );

  Widget bar() => GetMaterialApp(
    home: Scaffold(
      floatingActionButton: AssistantCoachSlot(
        visit: () => const AssistantVisit(screen: 'JOBS'),
      ),
      bottomNavigationBar: Row(
        children: [
          const Expanded(child: SizedBox(height: 56)),
          AssistantEntrySlot(visit: () => const AssistantVisit(screen: 'JOBS')),
        ],
      ),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('nothing shows before the assistant is here', (tester) async {
    await tester.pumpWidget(bar());
    await settle(tester);

    expect(find.byType(AssistantEntryButton), findsNothing);
    expect(find.byType(AssistantCoach), findsNothing);
  });

  testWidgets('draws nothing more once it has been seen', (tester) async {
    register().introduced.value = false;
    await tester.pumpWidget(bar());
    await settle(tester);
    expect(find.byType(AssistantCoach), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);

    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(AssistantCoach), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the button shows once the server says the assistant is here, '
      'and opens the chat from the tab', (tester) async {
    register();
    await tester.pumpWidget(bar());
    await settle(tester);

    expect(find.byType(AssistantEntryButton), findsOneWidget);
    // The same glass as the tab bar it sits beside.
    expect(
      tester
          .widget<DuitGlass>(
            find.descendant(
              of: find.byType(AssistantEntryButton),
              matching: find.byType(DuitGlass),
            ),
          )
          .style,
      DuitGlassStyle.bar,
    );

    await tester.tap(find.bySemanticsLabel('AI 콩이에게 물어보기'));
    await settle(tester);

    expect(opened, [const AssistantVisit(screen: 'JOBS')]);
  });

  testWidgets('pops up only where there was no button before', (tester) async {
    double ink() => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(AssistantEntryButton),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;

    final service = register();
    await tester.pumpWidget(bar());
    service.available.value = false;
    await tester.pump();
    expect(find.byType(AssistantEntryButton), findsNothing);
    service.available.value = true;
    await tester.pump();
    expect(ink(), lessThan(1));
    await settle(tester);
    expect(ink(), 1);

    // Back from a place with tabs of its own, it is there at once.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(bar());
    expect(ink(), 1);
    await settle(tester);
  });

  testWidgets('its glass is not gray while it arrives', (tester) async {
    register();
    await tester.pumpWidget(bar());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expectNoGrayGlass(tester);
    }
    expect(find.byType(DuitGlass), findsOneWidget);
    await settle(tester);
  });

  testWidgets('assistive technology can press the button', (tester) async {
    final semantics = tester.ensureSemantics();
    register();
    await tester.pumpWidget(bar());
    await settle(tester);

    tester.semantics.tap(find.semantics.byLabel('AI 콩이에게 물어보기'));
    await settle(tester);

    expect(opened, hasLength(1));
    semantics.dispose();
  });

  testWidgets('the button stays away while the assistant is switched off', (
    tester,
  ) async {
    server.here = false;
    register();
    await tester.pumpWidget(bar());
    await settle(tester);

    expect(find.byType(AssistantEntryButton), findsNothing);
  });

  testWidgets('the first time, a bubble points the button out until it is '
      'closed', (tester) async {
    final service = register();
    service.introduced.value = false;
    await tester.pumpWidget(bar());
    await settle(tester);

    expect(find.text('궁금한 건 AI 콩이에게 물어보세요'), findsOneWidget);

    await tester.tap(find.byTooltip('안내 닫기'));
    await settle(tester);

    expect(find.text('궁금한 건 AI 콩이에게 물어보세요'), findsNothing);
    expect(service.introduced.value, isTrue);
    expect(find.byType(AssistantEntryButton), findsOneWidget);
  });

  testWidgets('pressing the bubble opens the chat too', (tester) async {
    final service = register();
    service.introduced.value = false;
    await tester.pumpWidget(bar());
    await settle(tester);

    await tester.tap(find.text('궁금한 건 AI 콩이에게 물어보세요'));
    await settle(tester);

    expect(opened, hasLength(1));
    expect(find.text('궁금한 건 AI 콩이에게 물어보세요'), findsNothing);
  });
}
