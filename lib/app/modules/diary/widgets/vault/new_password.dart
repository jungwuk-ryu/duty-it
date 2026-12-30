import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/password_look.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/page_pair.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/secret_field.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Where the password of the diary is chosen. A page of one's own shows how
/// much of it the server could read.
class NewPassword extends StatefulWidget {
  const NewPassword({
    super.key,
    required this.title,
    required this.note,
    required this.applyLabel,
    required this.isAmong,
    this.count,
    required this.onChosen,
    this.isThere = false,
    this.problem,
  });

  final String title;
  final String note;
  final String applyLabel;

  /// Whether the page of a day is one of those it locks.
  final bool Function(DiaryDay at) isAmong;

  /// How many those are, where not all of them are on this phone.
  final int? count;

  /// Goes on with the password. Returns why that did not work, if so.
  final Future<String?> Function(String password) onChosen;

  /// Whether the account has the pages already, under another password.
  final bool isThere;

  /// What is in the way from before.
  final String? problem;

  @override
  State<NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<NewPassword> {
  final _first = TextEditingController();
  final _again = TextEditingController();
  final _againFocus = FocusNode();
  late var _page = _lastPage();

  /// The pages may be locked while the app is left.
  late final Worker? _locking = switch (DiaryLock.current) {
    final lock? => ever(
      lock.isOpen,
      (_) => setState(() => _page = _lastPage()),
    ),
    null => null,
  };

  /// What was typed when anybody last looked.
  (String, String) _typed = ('', '');

  /// The password the app came up with, as long as it is the one.
  String? _suggested;
  bool _isShown = false;
  bool _isBusy = false;
  late String? _problem = widget.problem;

  @override
  void initState() {
    super.initState();
    _locking;
    _first.addListener(_changed);
    _again.addListener(_changed);
  }

  @override
  void dispose() {
    _locking?.dispose();
    _first.dispose();
    _again.dispose();
    _againFocus.dispose();
    super.dispose();
  }

  final _book = Get.find<DiaryBook>();

  int get _count =>
      widget.count ?? _book.pages.value.keys.where(widget.isAmong).length;

  /// The last one with a word on it; while there is none, or it is not to be
  /// seen, one that says what could be.
  DiaryPage _lastPage() {
    final role = _book.role ?? DiaryRole.nurse;
    final isLocked = DiaryLock.current?.isLocked ?? false;
    final now = Get.find<DutySpaceController>().readNow();
    return (isLocked ? const <DiaryPage>[] : _book.pagesOf(role))
            .where((page) => page.gist.isNotEmpty && widget.isAmong(page.at))
            .firstOrNull ??
        DiaryPage.blank(role, AppUtils.calendarDay(now)).edited({
          DiaryQuestion.text.name: DiaryQuestion.text.hintFor(role),
        }, now: now);
  }

  void _changed() {
    final typed = (_first.text, _again.text);
    // The cursor moved, that is all.
    if (typed == _typed) return;
    _typed = typed;
    setState(() {
      _problem = null;
      if (_suggested != null && _first.text != _suggested) {
        _suggested = null;
        _again.clear();
      }
    });
  }

  void _suggest() {
    final password = PasswordLook.suggest();
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    // Both at once, or the first would seem to be typed over.
    _typed = (password, password);
    _first.text = password;
    _again.text = password;
    setState(() {
      _suggested = password;
      _problem = null;
      // It has to be read to be kept.
      _isShown = true;
    });
  }

  PasswordLook get _look => PasswordLook.of(_first.text);

  bool get _isReady => _look.isEnough && _again.text == _first.text;

  Future<void> _goOn() async {
    if (!_isReady || _isBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isBusy = true);
    final problem = await widget.onChosen(_first.text);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _problem = problem;
    });
  }

  Widget _message(PasswordLook look) {
    final (first, again) = (_first.text, _again.text);
    if (_problem case final problem?) {
      return SecretMessage(problem, tone: SecretTone.bad);
    }
    if (first.isEmpty && widget.isThere) {
      return const SecretMessage('일지는 잠긴 그대로 두고 자물쇠만 바꿔요');
    }
    if (!look.isEnough) {
      return SecretMessage(
        look.words,
        tone: PasswordLook.hasOtherLetters(first)
            ? SecretTone.bad
            : SecretTone.plain,
      );
    }
    if (_suggested != null) {
      return SecretMessage(
        '다른 기기에서도 이대로 넣어요',
        tone: SecretTone.good,
        link: '다른 걸로',
        onLink: _isBusy ? null : _suggest,
      );
    }
    // One still being typed is not another one.
    return first.startsWith(again)
        ? SecretMessage(look.words, tone: SecretTone.good)
        : const SecretMessage('한 번 더 친 비밀번호가 달라요', tone: SecretTone.bad);
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    final isSame = _again.text.isNotEmpty && _again.text == _first.text;
    return ConditionSheet(
      title: widget.title,
      note: widget.note,
      applyLabel: widget.applyLabel,
      canApply: _isReady,
      // What it leads to may lie above, and take its time.
      isBusy: _isBusy && (ModalRoute.isCurrentOf(context) ?? true),
      onApply: () => unawaited(_goOn()),
      children: [
        PagePair(
          _page,
          count: _count,
          share: widget.isThere ? 1 : look.share,
          isLocked: widget.isThere || look.isEnough,
          isThere: widget.isThere,
          roster: Get.find<DutyStore>().roster.value,
          now: Get.find<DutySpaceController>().readNow(),
          isCut: isTight(context),
        ),
        const SizedBox(height: 4),
        _message(look),
        AutofillGroup(
          // Only one that locks the diary is worth keeping.
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            spacing: 8,
            children: [
              SecretField(
                label: '비밀번호',
                controller: _first,
                isShown: _isShown,
                enabled: !_isBusy,
                autofillHint: AutofillHints.newPassword,
                hint: '${PasswordLook.shortest}자부터',
                action: TextInputAction.next,
                onSubmitted: _againFocus.requestFocus,
                suffix: _first.text.isEmpty
                    ? TrayAction(
                        label: '추천 받기',
                        spoken: '비밀번호 추천 받기',
                        onTap: _suggest,
                      )
                    : SecretEye(
                        isShown: _isShown,
                        onTap: () => setState(() => _isShown = !_isShown),
                      ),
              ),
              SecretField(
                label: '한 번 더',
                controller: _again,
                focusNode: _againFocus,
                isShown: _isShown,
                enabled: !_isBusy,
                autofillHint: AutofillHints.newPassword,
                hint: '똑같이 적어요',
                onSubmitted: () => unawaited(_goOn()),
                suffix: isSame
                    ? SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: context.colors.positive,
                          semanticLabel: '똑같아요',
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
        const RecordNote('이름, 생일, 전화번호는 빼 주세요.'),
      ],
    );
  }
}
