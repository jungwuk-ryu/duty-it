import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/code_ground.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';

/// What a friend needs to add me, on a card with the name they are going to
/// see.
class MyCode extends StatelessWidget {
  /// For a friend who scans it.
  const MyCode.qr({
    super.key,
    required String? url,
    required this.me,
    required this.note,
    required this.until,
  }) : _code = url,
       _isQr = true;

  /// For a friend who is told it.
  const MyCode.digits({
    super.key,
    required String? digits,
    required this.me,
    required this.note,
    required this.until,
  }) : _code = digits,
       _isQr = false;

  /// Null while there is none.
  final String? _code;
  final bool _isQr;
  final MyProfile? me;

  /// What they do with it.
  final String note;

  /// How long it is good for, by Korea's clock.
  final DateTime? until;

  static const _size = 172.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final note = _code == null
        ? _isQr
              ? 'QR을 준비하고 있어요'
              : '코드를 준비하고 있어요'
        : this.note;
    return CodeGround(
      hasDuties: true,
      child: Column(
        children: [
          CodeCard(
            foot: _Name(me, width: _size),
            child: _isQr
                ? CardQr(_code, label: '내 친구 추가 QR', size: _size)
                : SizedBox.square(
                    dimension: _size,
                    child: Center(
                      child: CodeDigits(_code, color: QrPainter.ink, size: 64),
                    ),
                  ),
          ),
          const SizedBox(height: 18),
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            until == null || _code == null
                ? ''
                : '${DutyWords.clockOf(until!)}까지 쓸 수 있어요',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name(this.me, {required this.width});

  final MyProfile? me;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '친구에게 보이는 이름${me == null ? '' : ' ${me!.name}'}, 바꾸기',
    excludeSemantics: true,
    child: InkWell(
      onTap: () => unawaited(MyNameSheet.show(context)),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: width,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            Flexible(
              child: Text(
                me?.name ?? '내 이름',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: QrPainter.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                  height: 1.4,
                ),
              ),
            ),
            // Until they say it, friends see the account's nickname.
            if (me?.isChosen ?? true)
              const Icon(Icons.edit_rounded, size: 14, color: AppColors.g04)
            else
              const Text(
                '바꾸기',
                style: TextStyle(
                  color: AppColors.main,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
