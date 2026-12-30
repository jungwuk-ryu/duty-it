import 'dart:async';

import 'package:duty_it/app/core/diary/password_look.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/forgotten_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/secret_field.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Where the password opens a diary that another device wrote, or this one
/// before it was signed out.
class OpenDiary extends StatefulWidget {
  const OpenDiary(
    this.vault, {
    super.key,
    required this.onOpened,
    required this.onGone,
    this.problem,
  });

  final DiaryVault vault;

  /// The diary is open on this device now.
  final VoidCallback onOpened;

  /// There may be no such diary any more, for a reason if one is known.
  final void Function(String? problem) onGone;

  /// What is in the way from before.
  final String? problem;

  @override
  State<OpenDiary> createState() => _OpenDiaryState();
}

class _OpenDiaryState extends State<OpenDiary>
    with SingleTickerProviderStateMixin {
  final _password = TextEditingController();
  final _focus = FocusNode();
  late final _shaking = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  static final _shake = TweenSequence([
    for (final (from, to) in const [
      (0.0, -9.0),
      (-9.0, 8.0),
      (8.0, -5.0),
      (-5.0, 0.0),
    ])
      TweenSequenceItem(
        tween: Tween(
          begin: from,
          end: to,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
  ]);

  String _typed = '';
  bool _isShown = false;
  bool _isBusy = false;
  bool _isWrong = false;
  bool _isOpen = false;
  late String? _problem = widget.problem;

  @override
  void initState() {
    super.initState();
    _password.addListener(_changed);
  }

  @override
  void dispose() {
    _shaking.dispose();
    _password.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (_password.text == _typed) return;
    setState(() {
      _typed = _password.text;
      _isWrong = false;
      _problem = null;
    });
  }

  Future<void> _open() async {
    if (_typed.isEmpty || _isBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isBusy = true;
      _isWrong = false;
      _problem = null;
    });
    var (:opening, :trouble) = await widget.vault.tryToOpen(_typed);
    if (opening != null) trouble = await widget.vault.enter(opening);
    if (!mounted) return;
    switch (trouble) {
      case null:
        TextInput.finishAutofillContext();
        if (widget.vault.isAllItsOwn) DiaryLock.current?.passwordGiven();
        unawaited(HapticFeedback.mediumImpact());
        setState(() => _isOpen = true);
        final motion = DuoMotion.durationOf(context);
        if (motion != Duration.zero) {
          await Future<void>.delayed(
            motion + const Duration(milliseconds: 280),
          );
        }
        if (mounted) widget.onOpened();
      case DiaryTrouble.wrongSecret:
        unawaited(HapticFeedback.heavyImpact());
        if (!MediaQuery.disableAnimationsOf(context)) {
          unawaited(_shaking.forward(from: 0));
        }
        setState(() {
          _isBusy = false;
          _isWrong = true;
        });
        // Most only have to correct a letter, and see now which.
        _focus.requestFocus();
      case DiaryTrouble.changed || DiaryTrouble.signedOut:
        final problem = VaultWords.failed('열지', trouble);
        setState(() {
          _isBusy = false;
          _problem = problem;
        });
        widget.onGone(problem);
      case final trouble:
        setState(() {
          _isBusy = false;
          _problem = VaultWords.failed('열지', trouble);
        });
    }
  }

  Future<void> _forgot() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final isOpen = await ForgottenSheet.show(context, widget.vault);
    if (!mounted) return;
    isOpen ?? false ? widget.onOpened() : widget.onGone(null);
  }

  Widget _message(int unseen) {
    if (_problem case final problem?) {
      return SecretMessage(problem, tone: SecretTone.bad);
    }
    if (_isWrong) {
      return const SecretMessage(
        '비밀번호가 달라요. 여러 번 틀려도 일지는 지워지지 않아요',
        tone: SecretTone.bad,
      );
    }
    if (PasswordLook.hasOtherLetters(_typed)) {
      return const SecretMessage('일지 비밀번호는 영문, 숫자, 기호로만 되어 있어요');
    }
    return SecretMessage(switch (unseen) {
      0 when !widget.vault.isAllItsOwn => '넣으면 앞으로 쓰는 일지가 이어져요',
      0 => '넣으면 이 기기의 일지도 이어져요',
      1 => '잠긴 일지 1장이 기다려요',
      _ => '한 번만 넣으면 $unseen장이 모두 열려요',
    });
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '일지 비밀번호를 넣어 주세요',
    note: '정해 둔 비밀번호 그대로예요',
    applyLabel: '열기',
    canApply: _typed.isNotEmpty,
    isBusy: _isBusy,
    onApply: () => unawaited(_open()),
    children: [
      AnimatedBuilder(
        animation: _shaking,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            _shaking.isAnimating ? _shake.evaluate(_shaking) : 0,
            0,
          ),
          child: child,
        ),
        child: AnimatedContainer(
          duration: DuoMotion.durationOf(context),
          curve: DuoMotion.curve,
          height: isTight(context) ? 104 : 196,
          alignment: Alignment.center,
          child: FittedBox(child: LockedPages(isOpen: _isOpen)),
        ),
      ),
      Obx(() => _message(widget.vault.unseen.value)),
      AutofillGroup(
        // Only the one that opened it is worth keeping.
        onDisposeAction: AutofillContextAction.cancel,
        child: SecretField(
          label: '비밀번호',
          controller: _password,
          focusNode: _focus,
          isShown: _isShown,
          isWrong: _isWrong,
          enabled: !_isBusy,
          autofillHint: AutofillHints.password,
          action: TextInputAction.go,
          onSubmitted: () => unawaited(_open()),
          suffix: SecretEye(
            isShown: _isShown,
            onTap: () => setState(() => _isShown = !_isShown),
          ),
        ),
      ),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: SecretLink(
          '비밀번호를 잊었어요',
          onTap: _isBusy ? null : () => unawaited(_forgot()),
        ),
      ),
    ],
  );
}
