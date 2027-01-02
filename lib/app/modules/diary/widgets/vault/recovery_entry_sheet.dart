import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/new_password.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/secret_field.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Opens the diary with its recovery code, for somebody who forgot the
/// password and gets a new one here.
class RecoveryEntrySheet extends StatefulWidget {
  const RecoveryEntrySheet(this.vault, {super.key});

  /// Completes with true once the diary is open on this device.
  static Future<bool?> show(BuildContext context, DiaryVault vault) =>
      ConditionSheet.show(context, (_) => RecoveryEntrySheet(vault));

  final DiaryVault vault;

  @override
  State<RecoveryEntrySheet> createState() => _RecoveryEntrySheetState();
}

class _RecoveryEntrySheetState extends State<RecoveryEntrySheet> {
  final _field = TextEditingController();
  String _code = '';
  bool _isBusy = false;

  /// Why the code did not open it.
  String? _problem;

  @override
  void initState() {
    super.initState();
    _field.addListener(_changed);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _changed() {
    final code = RecoveryCodeFormatter.read(_field.text);
    if (code == _code) return;
    setState(() {
      _code = code;
      _problem = null;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final code = RecoveryCodeFormatter.read(data?.text ?? '');
    if (!mounted) return;
    if (code.isEmpty) {
      // An iPhone hands over nothing where the person did not allow it.
      setState(() => _problem = '붙여 넣지 못했어요. 코드를 다시 복사하거나 적어 주세요');
      return;
    }
    _field.text = RecoveryCodeFormatter.show(code);
    HapticFeedback.selectionClick();
  }

  Future<void> _open() async {
    if (_code.length < RecoveryCode.length || _isBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    final (:opening, :trouble) = await widget.vault.tryToOpen(
      _code,
      way: DiarySecret.recovery,
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _problem = switch (trouble) {
        null => null,
        DiaryTrouble.wrongSecret => '이 코드로는 열리지 않아요. 가장 나중에 받은 코드를 넣어 주세요',
        final trouble => VaultWords.failed('열지', trouble),
      };
    });
    if (opening == null) return;
    final isOpen = await _NewPasswordSheet.show(context, widget.vault, opening);
    if (mounted && (isOpen ?? false)) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final left = RecoveryCode.length - _code.length;
    return ConditionSheet(
      title: '복구 코드를 넣어 주세요',
      note: '가장 나중에 받은 ${RecoveryCode.length}자',
      applyLabel: '다음',
      canApply: left == 0,
      isBusy: _isBusy,
      onApply: () => unawaited(_open()),
      children: [
        const SizedBox(height: 4),
        Semantics(
          label: '복구 코드',
          // Its two rows are to stay two rows.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: WhileInSight(
              child: TextField(
                cursorOpacityAnimates: false,
                controller: _field,
                enabled: !_isBusy,
                minLines: 2,
                maxLines: 2,
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                // No keyboard but one with these letters.
                keyboardType: TextInputType.visiblePassword,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                inputFormatters: [RecoveryCodeFormatter()],
                onSubmitted: (_) => unawaited(_open()),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                style: _style(context.colors.text),
                decoration: dutyFieldDecoration(
                  context,
                  isDoubtful: _problem != null,
                ).copyWith(hint: const _Blanks()),
              ),
            ),
          ),
        ),
        switch (_problem) {
          _ when _code.isEmpty => SecretMessage(
            _problem ?? '띄어쓰기와 대문자는 자동',
            tone: _problem == null ? SecretTone.plain : SecretTone.bad,
            link: '붙여넣기',
            onLink: () => unawaited(_paste()),
          ),
          final problem? => SecretMessage(problem, tone: SecretTone.bad),
          null when left > 0 => SecretMessage('$left자 남음'),
          null => const SecretMessage('모두 입력됨', tone: SecretTone.good),
        },
      ],
    );
  }

  static TextStyle _style(Color color) => TextStyle(
    color: color,
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.4,
    height: 1.6,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// A dash for every letter that is to come. Letters there would be taken for a
/// code.
class _Blanks extends StatelessWidget {
  const _Blanks();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      RecoveryCodeFormatter.show('_' * RecoveryCode.length),
      textAlign: TextAlign.center,
      style: _RecoveryEntrySheetState._style(context.colors.icon)
          .copyWith(fontWeight: FontWeight.w500, letterSpacing: 5),
    ),
  );
}

/// Puts what is typed of a recovery code in two rows of three groups, the way
/// it stands on its card.
class RecoveryCodeFormatter extends TextInputFormatter {
  static const _perRow = 3;

  /// The letters of a code in [text], and nothing else.
  static String read(String text) => [
    for (final letter in RecoveryCode.tidy(text).split(''))
      if (RecoveryCode.letters.contains(letter)) letter,
  ].take(RecoveryCode.length).join();

  static String show(String code) {
    final groups = RecoveryCode.groupsOf(code);
    return [
      for (var at = 0; at < groups.length; at += _perRow)
        groups.skip(at).take(_perRow).join(' '),
    ].join('\n');
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var code = read(newValue.text);
    final cursor = newValue.selection.end;
    var before = cursor < 0
        ? code.length
        : read(newValue.text.substring(0, cursor)).length;
    // Taking out the blank between two groups means the letter before it.
    if (before > 0 &&
        newValue.text.length < oldValue.text.length &&
        code == read(oldValue.text)) {
      code = code.replaceRange(before - 1, before, '');
      before--;
    }
    return TextEditingValue(
      text: show(code),
      selection: TextSelection.collapsed(
        offset: before == 0
            ? 0
            : before + (before - 1) ~/ RecoveryCode.groupLength,
      ),
    );
  }
}

/// The password that takes the place of the forgotten one.
class _NewPasswordSheet extends StatelessWidget {
  const _NewPasswordSheet(this.vault, this.opening);

  static Future<bool?> show(
    BuildContext context,
    DiaryVault vault,
    DiaryOpening opening,
  ) => ConditionSheet.show(context, (_) => _NewPasswordSheet(vault, opening));

  final DiaryVault vault;
  final DiaryOpening opening;

  @override
  Widget build(BuildContext context) => NewPassword(
    title: '새 비밀번호를 정해 주세요',
    note: '복구 코드 확인됨',
    applyLabel: '바꾸고 열기',
    isAmong: vault.goesAlong,
    count: vault.count.value,
    isThere: true,
    onChosen: (password) async {
      final trouble = await vault.enter(opening, password: password);
      if (trouble != null) return VaultWords.failed('열지', trouble);
      TextInput.finishAutofillContext();
      if (vault.isAllItsOwn) DiaryLock.current?.passwordGiven();
      if (context.mounted) Navigator.of(context).pop(true);
      return null;
    },
  );
}
