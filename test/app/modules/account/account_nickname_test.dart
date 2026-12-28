import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/modules/account/views/account_view.dart';
import 'package:duty_it/app/modules/account/widgets/account_bottom_modal.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

const _profile = AppUser(id: 1, nickname: '듀잇', email: 'duit@example.test');

class _Auth extends AuthService {
  _Auth(this.profile);

  AppUser? profile;

  @override
  // The fixture never authenticates or loads a real account.
  // ignore: must_call_super
  void onInit() {}

  @override
  AppUser? get appUser => profile;

  @override
  SocialProvider getLastUsedProvider() => SocialProvider.google;
}

class _Api extends ApiClient {
  final checked = <String>[];
  final changed = <String>[];

  /// Holds the answers back until it completes.
  Completer<void>? line;
  RequestResult<bool> availability = RequestSuccess(true);

  @override
  // The fixture never reaches a server.
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<bool>> isNicknameAvailable(String nickname) async {
    checked.add(nickname);
    await line?.future;
    return availability;
  }

  @override
  Future<RequestResult<bool>> updateCurrentUserNickname(String nickname) async {
    changed.add(nickname);
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<AppUser>> getCurrentUser() async =>
      RequestSuccess(_profile);
}

RequestFail _refusal(String message) => RequestFail(
  Response(
    statusCode: 0,
    bodyString: jsonEncode({
      'code': 'REFUSED',
      'message': message,
      'timestamp': '2026-12-24T09:00:00',
    }),
  ),
);

void main() {
  late _Api api;

  tearDown(Get.reset);

  /// The nickname sheet over the account page, over the settings.
  Future<void> open(WidgetTester tester, {AppUser? profile = _profile}) async {
    Get.put<AuthService>(_Auth(profile));
    Get.put<ApiClient>(api = _Api());
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        // Messages show above every page, as in the app.
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        initialRoute: Routes.SETTINGS,
        getPages: [
          GetPage(
            name: Routes.SETTINGS,
            page: () => const Scaffold(body: Text('설정')),
          ),
          GetPage(
            name: Routes.ACCOUNT,
            page: () => const AccountView(),
            binding: BindingsBuilder.put(AccountViewController.new),
          ),
        ],
      ),
    );
    unawaited(Get.toNamed(Routes.ACCOUNT));
    await tester.pumpAndSettle();
    await tester.tap(find.text('닉네임 변경'));
    await tester.pumpAndSettle();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }

  /// Lets a message come and go.
  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  final sheet = find.byType(AccountBottomModal);
  String typed(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('the sheet starts with the nickname', (tester) async {
    await open(tester);
    expect(typed(tester), '듀잇');
  });

  for (final duringCheck in [false, true]) {
    testWidgets(
      'a nickname stays with the sheet owner (checking $duringCheck)',
      (tester) async {
        await open(tester);
        final auth = Get.find<AuthService>() as _Auth;
        await tester.enterText(find.byType(TextField), '새닉네임');
        if (duringCheck) {
          api.line = Completer();
          await done(tester);
          expect(api.checked, ['새닉네임']);
        }
        auth.profile = const AppUser(id: 2, nickname: '다른 회원');
        if (duringCheck) {
          api.line!.complete();
        } else {
          await done(tester);
          expect(api.checked, isEmpty);
        }
        await settle(tester);
        expect(api.changed, isEmpty);
      },
    );
  }

  testWidgets('the sheet starts empty while the profile has not loaded', (
    tester,
  ) async {
    await open(tester, profile: null);
    expect(typed(tester), '');
    expect(find.text('0/10'), findsOneWidget);
  });

  // A keyboard with ㅣ, ㆍ and ㅡ types 어 as ㅇ, ㅇㆍ, 어, and 여 through ᆢ.
  for (final dot in ['ㆍ', 'ᆞ', 'ᆢ', '·']) {
    testWidgets('a vowel can be typed through $dot', (tester) async {
      await open(tester);
      final composing = 'ㅇ$dot';
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: composing,
          selection: const TextSelection.collapsed(offset: 2),
          composing: const TextRange(start: 0, end: 2),
        ),
      );
      await tester.pump();
      expect(typed(tester), composing);
    });
  }

  testWidgets('the tenth syllable can be typed through a dot too', (
    tester,
  ) async {
    await open(tester);
    for (final text in ['가나다라마바사아자ㅇ', '가나다라마바사아자ㅇㆍ']) {
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
          composing: TextRange(start: 9, end: text.length),
        ),
      );
      await tester.pump();
      expect(typed(tester), text);
    }
  });

  testWidgets('a name left with a dot in it is not sent', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '듀ㅇㆍ');
    await done(tester);
    await tester.pump();
    expect(findText('닉네임은 한글·영문·숫자만 쓸 수 있어요'), findsOneWidget);
    expect(api.checked, isEmpty);
    await settle(tester);
    expect(sheet, findsOneWidget);
  });

  testWidgets('a new name closes the sheet, not the page below', (
    tester,
  ) async {
    await open(tester);
    api.line = Completer();
    await tester.enterText(find.byType(TextField), '듀잇이');
    await done(tester);
    // Sent again while the server has yet to answer.
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await done(tester);
    api.line!.complete();
    await settle(tester);
    expect(api.changed, ['듀잇이']);
    expect(sheet, findsNothing);
    expect(find.byType(AccountView), findsOneWidget);
  });

  testWidgets('a sheet left before the answer closes nothing else', (
    tester,
  ) async {
    await open(tester);
    api.line = Completer();
    await tester.enterText(find.byType(TextField), '듀잇이');
    await done(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);

    api.line!.complete();
    await settle(tester);
    expect(find.byType(AccountView), findsOneWidget);
  });

  testWidgets('the name it already has only closes the sheet', (tester) async {
    await open(tester);
    api.availability = _refusal('이미 사용 중인 닉네임입니다.');
    await done(tester);
    await settle(tester);
    expect(api.checked, isEmpty);
    expect(sheet, findsNothing);
    expect(find.byType(AccountView), findsOneWidget);
  });

  testWidgets('a name that cannot be checked is told why', (tester) async {
    await open(tester);
    api.availability = _refusal('네트워크 연결을 확인해 주세요.');
    await tester.enterText(find.byType(TextField), '듀잇이');
    await done(tester);
    await tester.pump();
    expect(findText('네트워크 연결을 확인해 주세요.'), findsOneWidget);
    await settle(tester);
    expect(api.changed, isEmpty);
    expect(sheet, findsOneWidget);

    // It can be sent again.
    api.availability = RequestSuccess(true);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await done(tester);
    await settle(tester);
    expect(api.changed, ['듀잇이']);
    expect(sheet, findsNothing);
  });
}
