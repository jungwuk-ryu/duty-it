import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const statusBar = 40.0;
  const barBottom = statusBar + DuitAppBarActions.extent + 16;
  const bodyKey = ValueKey('body');

  Future<double> pump(
    WidgetTester tester, {
    required bool extend,
    bool reduceTransparency = false,
  }) async {
    late double topPadding;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: statusBar)),
          child: DuoLayoutScope(
            data: DuoLayoutData(reduceTransparency: reduceTransparency),
            child: DuitDetailScaffold(
              title: const SizedBox.shrink(),
              onBack: () {},
              extendBodyBehindAppBar: extend,
              body: Builder(
                builder: (context) {
                  topPadding = MediaQuery.paddingOf(context).top;
                  return const SizedBox.expand(key: bodyKey);
                },
              ),
            ),
          ),
        ),
      ),
    );
    return topPadding;
  }

  testWidgets('extended body scrolls under a progressively blurred bar', (
    tester,
  ) async {
    final topPadding = await pump(tester, extend: true);
    expect(tester.getRect(find.byKey(bodyKey)).top, 0);
    expect(topPadding, barBottom);
    final blur = find.byType(DuitScrollEdgeBlur);
    expect(blur, findsOneWidget);
    expect(tester.getRect(blur).top, 0);
    expect(tester.getSize(blur).height, barBottom);
    expect(
      find.descendant(of: blur, matching: find.byType(BackdropFilter)),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('default body stays below an opaque bar', (tester) async {
    await pump(tester, extend: false);
    expect(tester.getRect(find.byKey(bodyKey)).top, barBottom);
    expect(find.byType(DuitScrollEdgeBlur), findsNothing);
  });

  testWidgets('reduced transparency replaces the blur with a solid bar', (
    tester,
  ) async {
    await pump(tester, extend: true, reduceTransparency: true);
    expect(
      find.descendant(
        of: find.byType(DuitScrollEdgeBlur),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  });
}
