import 'package:duty_it/app/widgets/bottom_bar_safe_area.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  const channel = MethodChannel(BottomBarSafeArea.channelName);

  /// What the system was told to keep videos off, null for nothing any more.
  late List<Rect?> told;

  setUp(() {
    told = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'keepClear');
          final bar = (call.arguments as Map?)?.cast<String, double>();
          told.add(
            bar == null
                ? null
                : Rect.fromLTWH(
                    bar['x']!,
                    bar['y']!,
                    bar['width']!,
                    bar['height']!,
                  ),
          );
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    Get.reset();
  });

  void phone(WidgetTester tester) {
    const insets = FakeViewPadding(top: 47, bottom: 34);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 844)
      ..viewPadding = insets
      ..padding = insets;
    addTearDown(tester.view.reset);
  }

  Widget page([double barHeight = 70]) => Scaffold(
    bottomNavigationBar: BottomBarSafeArea(child: SizedBox(height: barHeight)),
  );

  const bar = Rect.fromLTRB(0, 740, 390, 810);

  Widget app() => GetMaterialApp(
    home: page(),
    navigatorObservers: [BottomBarSafeArea.pageObserver],
  );

  testWidgets('videos keep off the bar wherever it is', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: page()));
    expect(told, [bar]);

    // Larger text makes the bar taller.
    await tester.pumpWidget(MaterialApp(home: page(90)));
    expect(told.skip(1), [const Rect.fromLTRB(0, 720, 390, 810)]);

    // The screen turns on one side, and then on the other.
    tester.view.physicalSize = const Size(844, 390);
    for (final insets in const [
      FakeViewPadding(left: 47, bottom: 21),
      FakeViewPadding(right: 47, bottom: 21),
    ]) {
      tester.view
        ..viewPadding = insets
        ..padding = insets;
      await tester.pump();
    }
    expect(told.skip(2), [const Rect.fromLTRB(0, 279, 844, 369)]);

    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    expect(told.skip(3), [null]);
  });

  testWidgets('a keyboard over the bar changes nothing', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: page()));
    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 336)
      ..padding = const FakeViewPadding(top: 47);
    await tester.pump();
    expect(told, [bar]);
  });

  testWidgets('another page takes the place of the bar while it shows', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(app());
    Get.to<void>(() => const Scaffold());
    await tester.pumpAndSettle();
    expect(told, [bar, null]);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(told, [bar, null, bar]);
  });

  testWidgets('login and chat cover the bar even with a transparent route', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(app());
    Get.key.currentState!.push<void>(
      GetPageRoute<void>(
        page: () => const Scaffold(),
        opaque: false,
        showCupertinoParallax: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(told, [bar, null]);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(told, [bar, null, bar]);
  });

  testWidgets('a bar mounted under login waits for the page to return', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [BottomBarSafeArea.pageObserver],
        home: Builder(
          builder: (context) => MediaQuery.sizeOf(context).width > 600
              ? const Scaffold()
              : page(),
        ),
      ),
    );
    Get.to<void>(() => const Scaffold(), opaque: false);
    await tester.pumpAndSettle();
    // Unfolding switches to the navigation rail, folding remounts the bar.
    tester.view.physicalSize = const Size(850, 844);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(told, [bar, null]);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(told, [bar, null, bar]);
  });

  testWidgets('videos stay where they are when a sheet or a dialog opens', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(app());
    final context = tester.element(find.byType(Scaffold));
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('sheet'),
    );
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    showDialog<void>(context: context, builder: (_) => const Text('dialog'));
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(told, [bar]);
  });

  testWidgets('a page that replaces another keeps videos off its own bar', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(app());
    Get.offAll<void>(() => page(90));
    await tester.pumpAndSettle();
    expect(find.byType(BottomBarSafeArea), findsOneWidget);
    expect(told, [bar, const Rect.fromLTRB(0, 720, 390, 810)]);
  });

  testWidgets('the bar stays put while iOS counts it as safe area', (
    tester,
  ) async {
    const layout = MethodChannel('com.dutyit.app/layout');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(layout, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(layout, null));
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => DuoLayout(child: child!),
        home: page(),
      ),
    );
    tester.binding.channelBuffers.push(
      layout.name,
      const StandardMethodCodec().encodeSuccessEnvelope({'bottomInset': 34.0}),
      (_) {},
    );
    await tester.pump();
    final area = tester.getRect(find.byType(BottomBarSafeArea));
    // It comes down beside the home indicator.
    expect(area, const Rect.fromLTRB(0, 844 - 70 - 16, 390, 844));

    const insets = FakeViewPadding(top: 47, bottom: 34 + 70);
    tester.view
      ..viewPadding = insets
      ..padding = insets;
    await tester.pump();
    expect(tester.getRect(find.byType(BottomBarSafeArea)), area);
    // Only what is over the system's own room has to be told.
    expect(told, [const Rect.fromLTRB(0, 844 - 70 - 16, 390, 810)]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a failed request can be retried at the same position', (
    tester,
  ) async {
    phone(tester);
    var attempts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (++attempts == 1) throw PlatformException(code: 'unavailable');
          return null;
        });
    await tester.pumpWidget(MaterialApp(home: page()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(attempts, 1);
    // A change to a different edge leaves the requested rectangle unchanged.
    tester.view.viewPadding = const FakeViewPadding(top: 50, bottom: 34);
    await tester.pump();
    expect(attempts, 2);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pump();
    expect(attempts, 2);
  });

  testWidgets('a failed clear is retried while the bar is still hidden', (
    tester,
  ) async {
    phone(tester);
    var clears = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.arguments == null && ++clears == 1) {
            throw PlatformException(code: 'unavailable');
          }
          return null;
        });
    await tester.pumpWidget(app());
    Get.to<void>(() => const Scaffold(), opaque: false);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(380, 800);
    await tester.pump();
    expect(clears, 2);
  });

  testWidgets('works as a plain SafeArea where the system takes no requests', (
    tester,
  ) async {
    // No answer is how a system without a handler answers.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(channel.name, (_) async => null);
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: page()));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BottomBarSafeArea)).height, 70 + 34);
    expect(tester.takeException(), isNull);
  });
}
