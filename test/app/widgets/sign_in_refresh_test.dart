import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth extends AuthService {
  bool signedIn = false;

  @override
  // The fixture supplies auth state without production storage or providers.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => signedIn;
}

class _Screen extends StatefulWidget {
  const _Screen();

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> with SignInRefresh {
  int reloads = 0;

  @override
  void onSignedIn() => setState(() => reloads++);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('reloads $reloads'),
        TextButton(
          onPressed: () => Get.toNamed('/cover'),
          child: const Text('덮기'),
        ),
      ],
    ),
  );
}

void main() {
  late _Auth auth;

  setUp(() {
    Get.testMode = true;
    auth = Get.put<AuthService>(_Auth()) as _Auth;
  });
  tearDown(Get.reset);

  Future<void> cover(WidgetTester tester, {required bool signIn}) async {
    await tester.tap(find.text('덮기'));
    await tester.pumpAndSettle();
    auth.signedIn = signIn;
    Get.back();
    await tester.pumpAndSettle();
  }

  testWidgets('reloads once when a login finished while it was covered', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const _Screen()),
          GetPage(name: '/cover', page: () => const Scaffold()),
        ],
      ),
    );
    expect(find.text('reloads 0'), findsOneWidget);

    await cover(tester, signIn: true);
    expect(find.text('reloads 1'), findsOneWidget);

    // Neither returning with the same account nor signing out reloads.
    await cover(tester, signIn: true);
    await cover(tester, signIn: false);
    expect(find.text('reloads 1'), findsOneWidget);
  });
}
