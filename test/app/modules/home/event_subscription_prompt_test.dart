import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home/widgets/event_subscription_intro_dialog.dart';
import 'package:duty_it/app/modules/home/widgets/event_subscription_prompt.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  setUp(() {
    Get.reset();
    Get.testMode = true;
  });
  tearDown(Get.reset);

  Future<void> mountDialog(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool dark = false,
    double scale = 1,
    String? edge,
    bool folded = false,
    void Function(bool?)? onResult,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final layout = DuoLayoutData(
      isDuo: edge != null,
      verticalBarEdge: edge,
      divisions: folded ? [Rect.fromLTWH(480, 0, 24, size.height)] : [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) {
          final media = MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            padding: EdgeInsets.fromLTRB(
              edge == 'left' ? 84 : 0,
              edge == null && size.width < 600 ? 24 : 0,
              edge == 'right' ? 84 : 0,
              24,
            ),
            displayFeatures: folded
                ? [
                    ui.DisplayFeature(
                      bounds: Rect.fromLTWH(480, 0, 24, size.height),
                      type: ui.DisplayFeatureType.hinge,
                      state: ui.DisplayFeatureState.postureHalfOpened,
                    ),
                  ]
                : [],
          );
          return MediaQuery(
            data: media,
            child: DuoLayoutScope(data: layout, child: child!),
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  final result = await showDialog<bool>(
                    context: context,
                    anchorPoint: Offset(edge == 'left' ? 108 : 24, 24),
                    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
                    builder: (_) => const EventSubscriptionIntroDialog(),
                  );
                  onResult?.call(result);
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets(
      'dialog controls have labels, touch targets and readable contrast ($dark)',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await mountDialog(tester, dark: dark);
        expect(find.text('알림 예시'), findsOneWidget);
        expect(find.text('키워드 · 행사 유형 · 주최를 골라 받아보세요.'), findsOneWidget);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        expect(tester.takeException(), isNull);
        semantics.dispose();
      },
    );
  }

  for (final config in [
    (const Size(320, 568), 2.0, null, false),
    (const Size(320, 568), 3.2, null, false),
    (const Size(568, 320), 1.5, null, false),
    (const Size(1280, 800), 1.0, null, false),
    (const Size(466, 678), 1.0, 'right', false),
    (const Size(1000, 700), 1.0, 'right', true),
    (const Size(1000, 700), 1.0, 'left', true),
  ]) {
    testWidgets('dialog stays usable in $config', (tester) async {
      bool? result;
      await mountDialog(
        tester,
        size: config.$1,
        scale: config.$2,
        edge: config.$3,
        folded: config.$4,
        onResult: (value) => result = value,
      );
      final surface = tester.getRect(find.byType(Dialog));
      expect(surface.left, greaterThanOrEqualTo(config.$3 == 'left' ? 84 : 0));
      expect(
        surface.right,
        lessThanOrEqualTo(
          config.$4 ? 480 : config.$1.width - (config.$3 == 'right' ? 84 : 0),
        ),
      );
      expect(find.text('관심 행사 고르기').hitTestable(), findsOneWidget);
      await tester.tap(find.text('관심 행사 고르기'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dismissal in ['close', 'later', 'outside', 'back', 'escape']) {
    testWidgets('$dismissal dismisses without subscribing', (tester) async {
      bool? result;
      await mountDialog(tester, onResult: (value) => result = value);
      switch (dismissal) {
        case 'close':
          await tester.tap(find.byTooltip('새 행사 알림 안내 닫기'));
        case 'later':
          await tester.tap(find.text('나중에'));
        case 'outside':
          await tester.tapAt(const Offset(4, 4));
        case 'back':
          await tester.binding.handlePopRoute();
        case 'escape':
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      }
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
      expect(result, isNot(true));
    });
  }

  testWidgets(
    'keyboard focus remains inside the modal and is restored on dismissal',
    (tester) async {
      await mountDialog(tester);
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focusContext = FocusManager.instance.primaryFocus?.context;
        expect(
          focusContext?.findAncestorWidgetOfExactType<Dialog>(),
          isNotNull,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('열기').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'existing signed-in users receive the introduction after idle without scrolling, and never twice',
    (tester) async {
      final changes = StreamController<String?>.broadcast();
      final seen = <String>{};
      var reads = 0;
      final service = EventSubscriptionPromptService(
        currentUid: () => 'A',
        authChanges: changes.stream,
        hasSeen: (uid) async => seen.contains(uid),
        markSeen: (uid) async => seen.add(uid),
        loadSubscriptions: () async {
          reads++;
          return RequestSuccess([]);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventSubscriptionPrompt(
              service: service,
              canOffer: () => true,
              child: const Text('전체 행사 목록'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 2900));
      expect(reads, 0);
      await tester.pump(const Duration(milliseconds: 101));
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsOneWidget);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
      expect(reads, 1);
      expect(seen, {'A'});
      await tester.pumpWidget(const SizedBox());
      await changes.close();
    },
  );

  testWidgets(
    'a successful login waits for a ready list; guests and incomplete login are never prompted',
    (tester) async {
      final changes = StreamController<String?>.broadcast(sync: true);
      String? uid;
      var ready = false;
      var sessionReady = false;
      var reads = 0;
      late StateSetter rebuild;
      final service = EventSubscriptionPromptService(
        currentUid: () => uid,
        authChanges: changes.stream,
        isSessionReady: () => sessionReady,
        hasSeen: (_) async => false,
        markSeen: (_) async {},
        loadSubscriptions: () async {
          reads++;
          return RequestSuccess([]);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return EventSubscriptionPrompt(
                  service: service,
                  canOffer: () => ready,
                  child: const Text('전체 행사 목록'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 0);
      uid = 'A';
      changes.add(uid);
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 0);
      sessionReady = true;
      rebuild(() => ready = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2900));
      expect(reads, 0);
      await tester.pump(const Duration(milliseconds: 101));
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsOneWidget);
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await changes.close();
    },
  );

  testWidgets(
    'holding a pointer delays the prompt until interaction finishes',
    (tester) async {
      final changes = StreamController<String?>.broadcast();
      var reads = 0;
      final service = EventSubscriptionPromptService(
        currentUid: () => 'A',
        authChanges: changes.stream,
        hasSeen: (_) async => false,
        markSeen: (_) async {},
        loadSubscriptions: () async {
          reads++;
          return RequestSuccess([]);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventSubscriptionPrompt(
              service: service,
              canOffer: () => true,
              child: const SizedBox.expand(child: Text('전체 행사 목록')),
            ),
          ),
        ),
      );
      final pointer = await tester.startGesture(const Offset(100, 100));
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 0);
      await pointer.up();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await changes.close();
    },
  );

  testWidgets(
    'offer waits for browsing to settle; choosing opens settings once',
    (tester) async {
      final changes = StreamController<String?>.broadcast(sync: true);
      final seen = <String>{};
      var chosen = 0;
      var reads = 0;
      final service = EventSubscriptionPromptService(
        currentUid: () => 'A',
        authChanges: changes.stream,
        hasSeen: (uid) async => seen.contains(uid),
        markSeen: (uid) async => seen.add(uid),
        loadSubscriptions: () async {
          reads++;
          return RequestSuccess([]);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: EventSubscriptionPrompt(
              service: service,
              canOffer: () => true,
              onChoose: () async => chosen++,
              child: ListView.builder(
                itemCount: 40,
                itemBuilder: (_, i) =>
                    SizedBox(height: 120, child: Text('행사 $i')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 0);
      await tester.drag(find.byType(ListView), const Offset(0, -550));
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
      await tester.pump(const Duration(milliseconds: 3001));
      await tester.pumpAndSettle();
      expect(find.byType(EventSubscriptionIntroDialog), findsOneWidget);
      expect(seen, {'A'});
      await tester.tap(find.text('관심 행사 고르기'));
      await tester.pumpAndSettle();
      expect(chosen, 1);
      await tester.drag(find.byType(ListView), const Offset(0, -550));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
      await changes.close();
    },
  );

  for (final restriction in ['filtered', 'keyboard', 'screen-reader']) {
    testWidgets('browsing does not interrupt $restriction interaction', (
      tester,
    ) async {
      final changes = StreamController<String?>.broadcast();
      var reads = 0;
      final service = EventSubscriptionPromptService(
        currentUid: () => 'A',
        authChanges: changes.stream,
        hasSeen: (_) async => false,
        markSeen: (_) async {},
        loadSubscriptions: () async {
          reads++;
          return RequestSuccess([]);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              accessibleNavigation: restriction == 'screen-reader',
              viewInsets: EdgeInsets.only(
                bottom: restriction == 'keyboard' ? 250 : 0,
              ),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: EventSubscriptionPrompt(
              service: service,
              canOffer: () => restriction != 'filtered',
              child: ListView.builder(
                itemCount: 40,
                itemBuilder: (_, i) =>
                    SizedBox(height: 120, child: Text('행사 $i')),
              ),
            ),
          ),
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -550));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
      expect(reads, 0);
      await tester.pumpWidget(const SizedBox());
      await changes.close();
    });
  }

  testWidgets('account change removes only the owned introduction route', (
    tester,
  ) async {
    final changes = StreamController<String?>.broadcast(sync: true);
    String? uid = 'A';
    final service = EventSubscriptionPromptService(
      currentUid: () => uid,
      authChanges: changes.stream,
      hasSeen: (_) async => false,
      markSeen: (_) async {},
      loadSubscriptions: () async => RequestSuccess([]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EventSubscriptionPrompt(
            service: service,
            canOffer: () => true,
            child: ListView.builder(
              itemCount: 40,
              itemBuilder: (_, i) =>
                  SizedBox(height: 120, child: Text('행사 $i')),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -550));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 3001));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(EventSubscriptionIntroDialog));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('다른 화면')),
      ),
    );
    await tester.pumpAndSettle();
    uid = 'B';
    changes.add(uid);
    await tester.pumpAndSettle();
    expect(find.text('다른 화면'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EventSubscriptionIntroDialog), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await changes.close();
  });
}
