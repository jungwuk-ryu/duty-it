import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final key = GlobalKey<DuitSidebarState>();
  var taps = 0;

  Widget sidebar() => DuitSidebar(
    key: key,
    menu: Center(
      child: GestureDetector(onTap: () => taps++, child: const Text('앱 설정')),
    ),
    child: const Scaffold(body: TextField(autofocus: true)),
  );

  Widget app({ThemeData? theme}) =>
      MaterialApp(theme: theme ?? AppTheme.light, home: sidebar());

  bool fieldFocused() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>() !=
      null;

  setUp(() => taps = 0);

  testWidgets('opens over the content and closes on a tap outside its items', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(fieldFocused(), isTrue);
    expect(find.text('앱 설정'), findsNothing);

    key.currentState!.open();
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isTrue);
    expect(find.byType(BackdropFilter), findsOneWidget);
    // Above the Scaffold, the menu still gets the app's text styles.
    final label = tester.element(find.text('앱 설정'));
    expect(Material.maybeOf(label), isNotNull);
    expect(
      DefaultTextStyle.of(label).style.decoration,
      isNot(TextDecoration.underline),
    );
    // The content behind loses focus, which also hides the keyboard.
    expect(fieldFocused(), isFalse);

    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(key.currentState!.isOpen, isTrue);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isFalse);
    expect(find.text('앱 설정'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing moves in the content behind it', (tester) async {
    bool moves() => TickerMode.valuesOf(
      tester.element(find.byType(TextField, skipOffstage: false)),
    ).enabled;

    await tester.pumpWidget(app());
    expect(moves(), isTrue);
    key.currentState!.open();
    await tester.pumpAndSettle();
    expect(moves(), isFalse);
    key.currentState!.close();
    await tester.pumpAndSettle();
    expect(moves(), isTrue);
  });

  testWidgets('a swipe from the trailing edge opens it and a swipe back '
      'closes it', (tester) async {
    await tester.pumpWidget(app());
    final size = tester.getSize(find.byType(DuitSidebar));

    await tester.dragFrom(Offset(size.width - 4, 300), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isTrue);
    expect(find.text('앱 설정'), findsOneWidget);

    await tester.dragFrom(const Offset(40, 300), const Offset(240, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back and Escape close the menu before leaving the route', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    key.currentState!.open();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isFalse);
    expect(find.byType(DuitSidebar), findsOneWidget);

    key.currentState!.open();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(key.currentState!.isOpen, isFalse);
  });

  testWidgets('reduced transparency uses a solid surface without blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(highContrast: true),
          child: sidebar(),
        ),
      ),
    );
    key.currentState!.open();
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('앱 설정'), findsOneWidget);
  });
}
