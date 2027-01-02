import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/event_tile.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:duty_it/app/widgets/touch_origin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../helpers/glass.dart';

void main() {
  testWidgets('glass fades without being drawn by itself first', (
    tester,
  ) async {
    Widget faded({required bool isOpaque}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(highContrast: isOpaque),
        child: const Scaffold(
          body: GlassFadeTransition(
            opacity: AlwaysStoppedAnimation(.25),
            child: DuitGlass(child: Text('메뉴')),
          ),
        ),
      ),
    );

    await tester.pumpWidget(faded(isOpaque: false));
    expectNoGrayGlass(tester);
    expect(
      LiquidGlassVisibility.of(tester.element(find.byType(DuitGlass))),
      .25,
    );

    // A solid fill lets nothing through, and fades as anything else.
    await tester.pumpWidget(faded(isOpaque: true));
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: find.text('메뉴'), matching: find.byType(Opacity)),
          )
          .opacity,
      .25,
    );
  });

  testWidgets('glass in a group shares one copy of what is behind it', (
    tester,
  ) async {
    const pieces = [
      DuitGlass(child: Text('뒤로')),
      DuitGlass(style: DuitGlassStyle.bar, child: Text('캘린더')),
      DuitGlass(child: Text('추가')),
    ];
    Widget page(Widget child, {bool isOpaque = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(highContrast: isOpaque),
        child: Scaffold(body: child),
      ),
    );

    await tester.pumpWidget(page(const Row(children: pieces)));
    expect(find.byType(LiquidGlassCapture), findsNWidgets(3));
    await tester.pumpWidget(
      page(const DuitGlassGroup(child: Row(children: pieces))),
    );
    expect(find.byType(LiquidGlassCapture), findsOneWidget);
    expect(find.byType(LiquidGlass), findsNWidgets(3));
    expect(find.text('캘린더'), findsOneWidget);
    // A solid fill needs none.
    await tester.pumpWidget(
      page(const DuitGlassGroup(child: Row(children: pieces)), isOpaque: true),
    );
    expect(find.byType(LiquidGlassCapture), findsNothing);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('$platform opaque fallback preserves controls and semantics', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: MediaQuery(
            data: const MediaQueryData(highContrast: true),
            child: DuoLayoutScope(
              data: const DuoLayoutData(reduceTransparency: true),
              child: Scaffold(
                body: DuitGlass(
                  child: TextButton(
                    onPressed: () => taps++,
                    child: const Text('메뉴'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(LiquidGlass), findsNothing);
      await tester.tap(find.text('메뉴'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
  for (final brightness in Brightness.values) {
    testWidgets('${brightness.name} tab bar glass hides more of what passes '
        'under it than other chrome', (tester) async {
      const chrome = Key('chrome');
      const bar = Key('bar');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Scaffold(
            body: Column(
              children: [
                DuitGlass(child: SizedBox.square(key: chrome, dimension: 48)),
                DuitGlass(
                  style: DuitGlassStyle.bar,
                  child: SizedBox.square(key: bar, dimension: 48),
                ),
              ],
            ),
          ),
        ),
      );

      double wash(Key key) => tester
          .widget<LiquidGlass>(
            find
                .ancestor(
                  of: find.byKey(key),
                  matching: find.byType(LiquidGlass),
                )
                .first,
          )
          .appearance!
          .tint
          .a;
      double tinted(Key key) =>
          LiquidGlassSettings.of(tester.element(find.byKey(key))).tintAmount;

      expect(wash(bar), greaterThan(wash(chrome)));
      expect(tinted(bar), greaterThan(tinted(chrome)));
    });
  }

  testWidgets('event bookmarks stay independent without backdrop copies', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final toggled = <int>[];
    final events = [const Event(id: 1), const Event(id: 2, isBookmarked: true)];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              AdaptivePagedSliver<int, Event>(
                eventTiles: true,
                state: PagingState(
                  pages: [events],
                  keys: [0],
                  hasNextPage: false,
                ),
                fetchNextPage: () {},
                builderDelegate: PagedChildBuilderDelegate(
                  itemBuilder: (_, event, _) => EventTile(
                    event: event,
                    onTap: () {},
                    onBookmarkTap: () => toggled.add(event.id),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FakeGlass), findsNWidgets(2));
    expect(tester.layers.whereType<BackdropFilterLayer>(), isEmpty);
    await tester.tap(find.byTooltip('북마크 저장'));
    await tester.tap(find.byTooltip('북마크 해제'));
    expect(toggled, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass a route slides in from off the screen is painted', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    var paints = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: const Scaffold(),
      ),
    );

    // An action at the far edge of a page, as the page slides in from the
    // right.
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: DuitGlass(
              child: CustomPaint(
                size: const Size.square(48),
                painter: _PaintCounter(() => paints++),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(paints, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass a route uncovers as it grows out of a touch is painted', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    var paints = 0;
    await tester.pumpWidget(
      TouchOrigin(
        child: MaterialApp(
          navigatorKey: navigator,
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomRight,
              child: TextButton(
                onPressed: () => navigator.currentState!.push(
                  PageRouteBuilder<void>(
                    opaque: false,
                    transitionDuration: FluidRouteTransition.duration,
                    reverseTransitionDuration: FluidRouteTransition.duration,
                    // A back button at the top of a page, like login's.
                    pageBuilder: (_, _, _) => Scaffold(
                      body: Align(
                        alignment: Alignment.topLeft,
                        child: DuitGlass(
                          child: CustomPaint(
                            size: const Size.square(48),
                            painter: _PaintCounter(() => paints++),
                          ),
                        ),
                      ),
                    ),
                    transitionsBuilder: (context, animation, secondary, page) =>
                        FluidRouteTransition().buildTransition(
                          context,
                          null,
                          null,
                          animation,
                          secondary,
                          page,
                        ),
                  ),
                ),
                child: const Text('로그인'),
              ),
            ),
          ),
        ),
      ),
    );

    // Opened from a touch at the bottom, the page's clip reaches the top
    // only as it grows.
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();

    expect(paints, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}

class _PaintCounter extends CustomPainter {
  _PaintCounter(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_PaintCounter oldDelegate) => false;
}
