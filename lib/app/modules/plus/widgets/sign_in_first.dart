import 'dart:async';

import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Says why 듀잇 플러스 needs an account, and leads to one.
class SignInFirst extends StatefulWidget {
  const SignInFirst({super.key});

  /// Whether somebody is signed in afterwards.
  static Future<bool> show(BuildContext context) async =>
      await ConditionSheet.show<bool>(context, (_) => const SignInFirst()) ??
      false;

  @override
  State<SignInFirst> createState() => _SignInFirstState();
}

class _SignInFirstState extends State<SignInFirst>
    with SignInRefresh<SignInFirst> {
  @override
  void onSignedIn() => Navigator.of(context).pop(true);

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '로그인하고 시작해요',
    note: '듀잇 플러스는 내 계정에 붙어요',
    applyLabel: '로그인하기',
    onApply: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
    children: const [
      SizedBox(height: 6),
      MarkedLine(
        mark: IconTile(Icons.devices_rounded),
        title: '폰을 바꿔도 그대로',
        text: '내 스티커와 대화를 계정에 이어 둬요',
      ),
      SizedBox(height: 14),
      MarkedLine(
        mark: IconTile(Icons.credit_card_rounded),
        title: '결제는 앱스토어로',
        text: '카드 정보는 듀잇에 오지 않아요',
      ),
      SizedBox(height: 14),
      MarkedLine(
        mark: IconTile(Icons.undo_rounded),
        title: '언제든 해지해요',
        text: '해지해도 만든 스티커는 그대로예요',
      ),
      SizedBox(height: 8),
    ],
  );
}
