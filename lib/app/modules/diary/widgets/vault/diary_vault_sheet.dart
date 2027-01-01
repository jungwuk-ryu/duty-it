import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/apart_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/new_password.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/open_diary.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/recovery_code_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The way to a diary that every device of a person can read: with a password
/// to be chosen, or with the one there is already.
class DiaryVaultSheet extends StatefulWidget {
  const DiaryVaultSheet(this.vault, {super.key});

  static Future<void> show(BuildContext context, DiaryVault vault) async {
    // How the pages are locked is for their owner to say, and which account
    // they go to. For what only comes here the password will do.
    if (vault.status.value != DiaryVaultStatus.closed || vault.bringsPages) {
      if (!await _isOwner() || !context.mounted) return;
    }
    await ConditionSheet.show<void>(context, (_) => DiaryVaultSheet(vault));
  }

  static Future<bool> _isOwner() =>
      DiaryLock.current?.open() ?? Future.value(true);

  final DiaryVault vault;

  @override
  State<DiaryVaultSheet> createState() => _DiaryVaultSheetState();
}

enum _Step { signIn, apart, password, opening }

class _DiaryVaultSheetState extends State<DiaryVaultSheet> with SignInRefresh {
  late var _step = _next;

  /// Whether it was said what becomes of the pages of another account.
  bool _isSettled = false;

  /// What the last step ran into.
  String? _problem;

  /// A diary drawn already, and with which password. Whoever comes back for
  /// another one keeps its code.
  ({DiaryStart start, String password})? _drawn;

  _Step get _next => !widget.vault.isSignedIn
      ? _Step.signIn
      : widget.vault.asksAboutApart && !_isSettled
      ? _Step.apart
      : widget.vault.status.value == DiaryVaultStatus.closed
      ? _Step.opening
      : _Step.password;

  @override
  void initState() {
    super.initState();
    // What was said the last time counts for nothing.
    widget.vault.takesAlong = false;
    unawaited(_look());
  }

  @override
  void onSignedIn() => unawaited(_look());

  /// Asks the account how things stand: another device may have been faster.
  Future<void> _look({String? problem}) async {
    await widget.vault.check();
    // What lies above has its own say.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    switch (widget.vault.status.value) {
      case DiaryVaultStatus.open:
        Navigator.of(context).pop();
      case DiaryVaultStatus.notOffered when widget.vault.isSignedIn:
        Navigator.of(context).pop();
        AppUtils.showSnackBar('지금은 일지를 계정에 보관할 수 없어요');
      default:
        setState(() {
          _step = _next;
          _problem = problem;
        });
    }
  }

  Future<void> _settle(bool goAlong) async {
    if (goAlong && !await DiaryVaultSheet._isOwner()) return;
    if (!mounted) return;
    widget.vault.takesAlong = goAlong;
    setState(() {
      _isSettled = true;
      _step = _next;
    });
  }

  Future<String?> _choose(String password) async {
    // Whoever began anew without the password was not asked yet.
    if (!await DiaryVaultSheet._isOwner() || !mounted) return null;
    var drawn = _drawn;
    if (drawn == null || drawn.password != password) {
      drawn = _drawn = (
        start: widget.vault.prepare(password, before: drawn?.start),
        password: password,
      );
    }
    final start = drawn.start;
    final outcome = await RecoveryCodeSheet.show(
      context,
      code: start.code,
      isFirst: true,
      onKept: () => widget.vault.turnOn(start),
    );
    if (!mounted) return null;
    switch (outcome) {
      case (trouble: null):
        TextInput.finishAutofillContext();
        Navigator.of(context).pop();
        return null;
      case (trouble: final trouble?):
        final isElsewhere = trouble == DiaryTrouble.alreadyOn;
        // That key and its code are of no use to anybody then.
        if (isElsewhere) _drawn = null;
        final problem = isElsewhere
            ? '다른 기기에서 이미 켰어요. 거기서 정한 비밀번호를 넣어 주세요'
            : VaultWords.failed('켜지', trouble);
        await _look(problem: problem);
        return problem;
      case null:
        // Back to the password. An attempt without an answer may have got
        // there all the same.
        unawaited(_look());
        return null;
    }
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.signIn => ConditionSheet(
      title: '로그인하고 잠가서 보내요',
      note: '잠근 일지를 내 계정에 보관해요',
      applyLabel: '로그인하기',
      onApply: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
      children: const [
        SizedBox(height: 6),
        MarkedLine(
          mark: IconTile(Icons.lock_outline_rounded),
          title: '듀잇도 못 읽어요',
          text: '내 비밀번호로 잠근 다음에만 보내요',
        ),
        SizedBox(height: 14),
        MarkedLine(
          mark: IconTile(Icons.devices_rounded),
          title: '다른 기기에서도 그대로',
          text: '비밀번호 하나로 모든 일지가 열려요',
        ),
        SizedBox(height: 14),
        MarkedLine(
          mark: IconTile(Icons.undo_rounded),
          title: '언제든 그만둬요',
          text: '계정에서 지우고 이 기기에만 둬요',
        ),
        SizedBox(height: 8),
      ],
    ),
    _Step.apart => ApartPages(
      key: const ValueKey(_Step.apart),
      count: widget.vault.apart.value,
      onChosen: (goAlong) => unawaited(_settle(goAlong)),
    ),
    _Step.password => NewPassword(
      key: const ValueKey(_Step.password),
      title: '일지 비밀번호를 정해 주세요',
      note: '하나만 정하면 모든 일지를 잠가서 서버로 보내요',
      applyLabel: '다음',
      isAmong: widget.vault.goesAlong,
      problem: _problem,
      onChosen: _choose,
    ),
    _Step.opening => OpenDiary(
      widget.vault,
      key: const ValueKey(_Step.opening),
      problem: _problem,
      onOpened: () => Navigator.of(context).pop(),
      onGone: (problem) => unawaited(_look(problem: problem)),
    ),
  };
}
