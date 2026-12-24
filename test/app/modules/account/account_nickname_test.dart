import 'dart:async';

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

const _profile = AppUser(id: 1, nickname: '듀잇', email: 'duit@example.test');

class _Auth extends AuthService {
  _Auth(this.profile);

  final AppUser? profile;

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
}
