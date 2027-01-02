import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/decor/sticker_heap.dart';
import 'package:duty_it/app/core/utils/perceived_color.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/bag_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/sticker_bag_view.dart';
import 'package:duty_it/app/services/tilt/phone_tilt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(366, 560);
  final goods = const Decor().goodsOf(
    StickerBag.mixed,
    today: DateTime(2027, 1, 2),
  );

  /// Takes what the phone tells of how it is held; null while nobody listens.
  MockStreamHandlerEventSink? sensor;
  late List<String> felt;

  /// In the test itself: what the sensor tells would come in real time if this
  /// was done before.
  void attach() {
    sensor = null;
    felt = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockStreamHandler(
            PhoneTilt.channel,
            MockStreamHandler.inline(
              onListen: (_, sink) {
                sensor = sink;
              },
              onCancel: (_) {
                sensor = null;
              },
            ),
          )
          ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              felt.add('${call.arguments}');
            }
            return null;
          });
    addTearDown(() {
      messenger
        ..setMockStreamHandler(PhoneTilt.channel, null)
        ..setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  void bagTest(String name, WidgetTesterCallback body) =>
      testWidgets(name, (tester) {
        attach();
        // There is a lot to draw at a phone's own sharpness.
        tester.view
          ..physicalSize = const Size(800, 600)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        return body(tester);
      });

  Widget page({
    bool moves = true,
    bool isShown = true,
    bool pours = false,
    bool isNight = false,
    double scrolled = 0,
    List<DecorItem>? having,
  }) => MaterialApp(
    home: TickerMode(
      enabled: isShown,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: -scrolled,
            width: size.width,
            height: size.height,
            child: RepaintBoundary(
              child: StickerBagView(
                goods: having ?? goods,
                isNight: isNight,
                moves: moves,
                pours: pours,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  BagScene scene(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(StickerBagView),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((paint) => paint.painter)
      .whereType<BagPainter>()
      .single
      .scene;

  StickerHeap heap(WidgetTester tester) => scene(tester).heap!;

  List<Offset> places(WidgetTester tester) => [
    for (final each in heap(tester).stickers) each.middle,
  ];

  double middle(WidgetTester tester) {
    final at = places(tester);
    return at.fold(0.0, (sum, each) => sum + each.dx) / at.length;
  }

  /// No frame is asked for, nor will be. Between two of them nothing says that
  /// there are more to come: that takes a moment of waiting.
  Future<void> expectNothingDrawn(WidgetTester tester) async {
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.binding.delayed(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
  }

  /// Until nothing moves, and the picture of that is drawn.
  Future<void> untilStill(WidgetTester tester) async {
    for (var i = 0; i < 900 && !heap(tester).isResting; i++) {
      await tester.pump(const Duration(milliseconds: 17));
    }
    expect(heap(tester).isResting, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  /// The stickers are real pictures, which takes real time to read.
  Future<void> untilPrinted(WidgetTester tester) async {
    for (var i = 0; i < 200; i++) {
      final shown = scene(tester);
      if (shown.film != null && shown.prints.length == goods.length) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(scene(tester).film, isNotNull);
    expect(scene(tester).prints, hasLength(goods.length));
    await untilStill(tester);
  }

  /// Has the phone held so that it pulls to the right, and down, by this much.
  Future<void> hold(WidgetTester tester, double right, double down) async {
    for (var i = 0; i < 12; i++) {
      sensor!.success(Float64List.fromList([right, down]));
      await tester.pump(const Duration(milliseconds: 33));
    }
    await untilStill(tester);
  }

  bagTest('they lie at its foot already, and nothing is drawn', (tester) async {
    await tester.pumpWidget(page());
    await untilPrinted(tester);
    expect(heap(tester).isResting, isTrue);
    for (final at in places(tester)) {
      expect(at.dy, inInclusiveRange(-StickerBagView.clearHeight(366) - 30, 0));
    }
    expect(sensor, isNotNull);
    // Held as it was, the phone has nothing to do.
    for (var i = 0; i < 20; i++) {
      sensor!.success(Float64List.fromList([.03 * (i % 2), .98]));
      await expectNothingDrawn(tester);
    }
  });

  bagTest('they roll to where the phone is held down, and lie still', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    await untilPrinted(tester);
    final before = middle(tester);
    await hold(tester, .5, .8);
    expect(middle(tester), greaterThan(before + 20));
    expect(heap(tester).isResting, isTrue);
    await expectNothingDrawn(tester);
    await hold(tester, -.5, .8);
    expect(middle(tester), lessThan(before - 20));
    // The other way up they end at the other end.
    await hold(tester, 0, -1);
    for (final at in places(tester)) {
      expect(at.dy, lessThan(-size.height / 2));
    }
  });

  bagTest('a touch has those around it hop', (tester) async {
    await tester.pumpWidget(page());
    await untilPrinted(tester);
    final before = places(tester);
    await tester.tapAt(const Offset(180, 530));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(felt, ['HapticFeedbackType.selectionClick']);
    expect(places(tester), isNot(before));
    await untilStill(tester);
    // There is nothing to flick up there.
    await tester.tapAt(const Offset(180, 100));
    await tester.pump();
    expect(felt, hasLength(1));
  });

  bagTest('they pour in where somebody has just chosen it', (tester) async {
    await tester.pumpWidget(page(pours: true));
    expect(places(tester).every((at) => at.dy < -size.height), isTrue);
    await untilPrinted(tester);
    expect(heap(tester).isResting, isTrue);
    expect(places(tester).every((at) => at.dy > -size.height / 2), isTrue);
  });

  bagTest('what is in it already stays as others come in', (tester) async {
    await tester.pumpWidget(page());
    await untilPrinted(tester);
    final mug = goods.first;
    final was = [
      for (final each in heap(tester).stickers)
        if (each.id == mug.id) each,
    ];
    await tester.pumpWidget(page(having: [mug, DecorItem.heart]));
    await untilStill(tester);
    expect(heap(tester).stickers, containsAll(was));
    expect(
      {for (final each in heap(tester).stickers) each.id},
      {mug.id, DecorItem.heart.id},
    );
  });

  group('nobody listens to the sensor', () {
    bagTest('where they are held still', (tester) async {
      await tester.pumpWidget(page(moves: false));
      await untilPrinted(tester);
      expect(sensor, isNull);
      final before = places(tester);
      await tester.tapAt(const Offset(180, 530));
      await tester.pumpAndSettle();
      expect(places(tester), before);
      await tester.pumpWidget(page());
      await tester.pump();
      expect(sensor, isNotNull);
      await hold(tester, .8, .5);
      // They go back to where they lie with the phone upright.
      await tester.pumpWidget(page(moves: false));
      await tester.pump();
      expect(sensor, isNull);
      expect(heap(tester).isResting, isTrue);
      await tester.pumpAndSettle();
    });

    bagTest('on a tab nobody looks at, and under a sheet', (tester) async {
      await tester.pumpWidget(page(isShown: false));
      await untilPrinted(tester);
      expect(sensor, isNull);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(sensor, isNotNull);

      final context = tester.element(find.byType(StickerBagView));
      showDialog<void>(context: context, builder: (_) => const Text('위에'));
      await tester.pumpAndSettle();
      expect(sensor, isNull);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(sensor, isNotNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(sensor, isNull);
    });

    bagTest('while the app is away', (tester) async {
      await tester.pumpWidget(page());
      await untilPrinted(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(sensor, isNull);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(sensor, isNotNull);
    });
  });

  bagTest('scrolled away they wait, and go on once they are back', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    await untilPrinted(tester);
    await hold(tester, .2, .9);
    await tester.pumpWidget(page(scrolled: 540));
    final before = places(tester);
    sensor!.success(Float64List.fromList([.9, .4]));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await expectNothingDrawn(tester);
    }
    expect(places(tester), before);
    // The phone is held as it was all the while.
    await tester.pumpWidget(page());
    await untilStill(tester);
    expect(places(tester), isNot(before));
  });

  for (final isNight in [false, true]) {
    bagTest('what is written over them can be read, night: $isNight', (
      tester,
    ) async {
      await tester.pumpWidget(page(isNight: isNight));
      await untilPrinted(tester);
      final inks = PaperInks.onBag(isNight: isNight);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(StickerBagView),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      // Upside down they all lie behind the days.
      for (final (right, down) in [(0.0, -1.0), (.7, -.7), (-.9, -.2)]) {
        await hold(tester, right, down);
        final bytes = (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData();
          expect(image.width, size.width);
          image.dispose();
          return bytes;
        }))!;
        final colors = <int>{};
        final written = (size.height - StickerBagView.clearHeight(size.width))
            .floor();
        for (var i = 0; i < written * size.width.toInt(); i++) {
          // In steps of four, or there would be too many to look at.
          colors.add(bytes.getUint32(4 * i) & 0xFCFCFCFF);
        }
        expect(colors.length, greaterThan(200), reason: 'there is a lot there');
        for (final (ink, least) in [
          (inks.text, 6.5),
          (inks.secondary, 5.5),
          (inks.muted, 4.5),
          (inks.sunday, 4.5),
          (inks.saturday, 4.5),
        ]) {
          var worst = 21.0;
          for (final rgba in colors) {
            final color = ui.Color(0xFF000000 | rgba >> 8);
            final contrast = PerceivedColor.contrast(ink, color);
            if (contrast < worst) worst = contrast;
          }
          expect(worst, greaterThanOrEqualTo(least), reason: '$ink');
        }
      }
    });
  }
}
