import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/in_app_push_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<OverlayState> _pumpApp(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (c) {
          context = c;
          return const Scaffold();
        },
      ),
    ),
  );
  return Navigator.of(context).overlay!;
}

InAppPush _push(String title, {VoidCallback? onOpen}) => InAppPush(
  title: title,
  body: '서울병원에서 새 채용공고를 올렸어요: 병동 간호사',
  kind: InAppPushKind.job,
  onOpen: onOpen ?? () {},
);

void main() {
  testWidgets('tapping the banner opens the push and closes it', (
    tester,
  ) async {
    final overlay = await _pumpApp(tester);
    var opened = 0;
    InAppPushBanner.show(
      _push('구독한 회사의 새 채용공고 🔔', onOpen: () => opened++),
      overlay: overlay,
    );
    await tester.pumpAndSettle();
    expect(find.text('구독한 회사의 새 채용공고 🔔'), findsOneWidget);
    expect(find.textContaining('병동 간호사'), findsOneWidget);

    await tester.tap(find.text('구독한 회사의 새 채용공고 🔔'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.byType(InAppPushBanner), findsNothing);
  });

  testWidgets('goes away by itself, and a newer push takes its place', (
    tester,
  ) async {
    final overlay = await _pumpApp(tester);
    InAppPushBanner.show(_push('첫 번째'), overlay: overlay);
    await tester.pumpAndSettle();
    InAppPushBanner.show(_push('두 번째'), overlay: overlay);
    await tester.pumpAndSettle();
    expect(find.text('첫 번째'), findsNothing);
    expect(find.text('두 번째'), findsOneWidget);

    await tester.pump(InAppPushBanner.defaultVisibleFor);
    await tester.pumpAndSettle();
    expect(find.byType(InAppPushBanner), findsNothing);
  });

  testWidgets('a swipe up dismisses it without opening it', (tester) async {
    final overlay = await _pumpApp(tester);
    var opened = 0;
    InAppPushBanner.show(
      _push('밀어서 닫기', onOpen: () => opened++),
      overlay: overlay,
    );
    await tester.pumpAndSettle();
    await tester.fling(find.text('밀어서 닫기'), const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(InAppPushBanner), findsNothing);
    expect(opened, 0);
  });
}
