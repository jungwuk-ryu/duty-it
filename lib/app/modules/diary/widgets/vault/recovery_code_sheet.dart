import 'dart:async';

import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_line.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/recovery_card.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/secret_field.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/pictures/photo_album.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Shows a recovery code before it counts. Nobody can show it again, so that
/// it is kept somewhere first.
class RecoveryCodeSheet extends StatefulWidget {
  const RecoveryCodeSheet({
    super.key,
    required this.code,
    required this.isFirst,
    required this.onKept,
  });

  /// Completes with null for somebody who left, and else with how it went.
  static Future<({DiaryTrouble? trouble})?> show(
    BuildContext context, {
    required String code,
    required bool isFirst,
    required Future<DiaryTrouble?> Function() onKept,
  }) => ConditionSheet.show(
    context,
    (_) => RecoveryCodeSheet(code: code, isFirst: isFirst, onKept: onKept),
  );

  final String code;

  /// Whether the diary is turned on with it, rather than open already.
  final bool isFirst;

  /// Has the code count from now on. Returns why it does not.
  final Future<DiaryTrouble?> Function() onKept;

  @override
  State<RecoveryCodeSheet> createState() => _RecoveryCodeSheetState();
}

class _RecoveryCodeSheetState extends State<RecoveryCodeSheet> {
  static const _album = PhotoAlbum();

  final _madeOn = Get.find<DutySpaceController>().readNow();

  /// Null until the phone has said.
  bool? _canAdd;
  bool _isKept = false;
  bool _isBusy = false;
  String? _problem;

  String get _verb => widget.isFirst ? '켜' : '바꾸';

  @override
  void initState() {
    super.initState();
    unawaited(
      _album.canAdd.then((canAdd) {
        if (mounted) setState(() => _canAdd = canAdd);
      }),
    );
  }

  Future<void> _save() async {
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    var isSaved = false;
    try {
      isSaved = await _album.add(
        await RecoveryPicture.draw(widget.code, madeOn: _madeOn),
        name: '듀잇 일지 복구 코드.png',
      );
    } catch (error, stack) {
      unawaited(
        reportError('Recovery card not drawn (${error.runtimeType})', stack),
      );
    }
    if (!mounted) return;
    if (isSaved) return _goOn();
    setState(() {
      _isBusy = false;
      _problem = '사진에 저장하지 못했어요. 복사하거나 종이에 적어 주세요';
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: RecoveryCode.groupsOf(widget.code).join(' ')),
    );
    if (mounted) await _goOn();
  }

  Future<void> _goOn() async {
    setState(() {
      _isKept = true;
      _isBusy = true;
      _problem = null;
    });
    final trouble = await widget.onKept();
    if (!mounted) return;
    switch (trouble) {
      // Trying again with this code may still do.
      case DiaryTrouble.unreachable ||
          DiaryTrouble.refused ||
          DiaryTrouble.keysChanged:
        setState(() {
          _isBusy = false;
          _problem = VaultWords.failed('$_verb지', trouble!);
        });
      default:
        Navigator.of(context).pop((trouble: trouble));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _canAdd ?? true;
    final main = switch ((_isKept, canAdd)) {
      (true, _) => (label: '다시 $_verb기', onTap: _goOn),
      (_, true) => (label: '사진으로 저장하고 $_verb기', onTap: _save),
      (_, false) => (label: '복사하고 $_verb기', onTap: _copy),
    };
    final others = [
      for (final (:label, :onTap) in [
        if (canAdd) (label: '복사하고 $_verb기', onTap: _copy),
        (label: '종이에 적었어요', onTap: _goOn),
      ])
        WideButton(
          label: label,
          onTap: _isBusy ? null : () => unawaited(onTap()),
        ),
    ];
    return PopScope(
      // The answer may be that it is on.
      canPop: !_isBusy,
      child: ConditionSheet(
        title: '복구 코드를 남겨 두세요',
        note: widget.isFirst
            ? '비밀번호를 잊었을 때 이 코드로 열어요'
            : '이 코드로 바꾸면 전에 받은 코드로는 열리지 않아요',
        footer: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (_problem case final problem?)
                SecretMessage(problem, tone: SecretTone.bad),
              AppNormalButton(
                text: main.label,
                loading: _isBusy,
                onTap: () => unawaited(main.onTap()),
              ),
              if (_isKept)
                const SizedBox.shrink()
              else if (stacksForText(context))
                ...others
              else
                Row(
                  spacing: 8,
                  children: [
                    for (final button in others) Expanded(child: button),
                  ],
                ),
            ],
          ),
        ),
        children: [
          WhileInSight(child: RecoveryCard(widget.code, madeOn: _madeOn)),
          const SizedBox(height: 18),
          const DiaryLine(
            mark: IconTile(Icons.person_outline_rounded),
            title: '내 계정에서만 통해요',
            text: '코드를 주운 사람이 있어도 내 계정으로 로그인해야 써요',
          ),
          const SizedBox(height: 12),
          const DiaryLine(
            mark: IconTile(Icons.key_outlined),
            title: '둘 다 잃으면 아무도 못 열어요',
            text: '듀잇은 비밀번호도 이 코드도 갖고 있지 않아요',
          ),
        ],
      ),
    );
  }
}
