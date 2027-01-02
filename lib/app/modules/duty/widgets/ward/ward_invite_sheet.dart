import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/pass_link_on.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/way_in.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Calls those who work with me into the ward, by a code or a link.
class WardInviteSheet extends StatefulWidget {
  const WardInviteSheet(this.keeper, {super.key});

  /// Into the ward [of], or into the one that is looked at.
  static Future<void> show(BuildContext context, {WardKeeper? of}) {
    final keeper = of ?? Get.find<FriendService>().ward;
    return ConditionSheet.show(context, (_) => WardInviteSheet(keeper));
  }

  final WardKeeper keeper;

  @override
  State<WardInviteSheet> createState() => _WardInviteSheetState();
}

class _WardInviteSheetState extends State<WardInviteSheet> {
  final _service = Get.find<FriendService>();
  WardKeeper get _keeper => widget.keeper;

  /// The code could not be had.
  bool _hasFailed = false;

  /// The link shows something to those who do not have the app.
  bool _isLinkThere = false;

  /// So many who are missing are named.
  static const _mostNames = 14;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_hasFailed) setState(() => _hasFailed = false);
    final result = await _keeper.loadInvite();
    if (!mounted) return;
    switch (result) {
      case RequestSuccess(:final data):
        final isThere = await _service.links.leads(data.url);
        if (mounted) setState(() => _isLinkThere = isThere);
      case RequestFail():
        setState(() => _hasFailed = true);
    }
  }

  Future<void> _renew() => showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .32),
    builder: (dialog) => AccountDialog(
      title: '새 코드로 바꿀까요?',
      content: '전에 보낸 코드와 링크는 못 쓰게 돼요.',
      actionText: '바꾸기',
      action: () async {
        final result = await _keeper.renewInvite();
        if (result is RequestFail) {
          AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
          return false;
        }
        if (dialog.mounted) Navigator.of(dialog).pop();
        return true;
      },
    ),
  );

  Future<void> _send(Ward ward, WardInvite invite) {
    final line = '${ward.hospital} ${ward.name} 근무표를 같이 봐요';
    final code = WardWords.code(invite.code);
    return sendText(
      context,
      _isLinkThere
          ? '$line\n${invite.url}\n초대 코드 $code'
          : '$line\n듀잇 앱 > 함께 > 초대 코드 $code',
      subject: line,
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final ward = _keeper.ward;
    final invite = _keeper.invite.value;
    if (ward == null) {
      return const ConditionSheet(
        title: '지금은 초대할 수 없어요',
        note: '병동에서 나왔어요',
        children: [SizedBox(height: 12)],
      );
    }
    final waiting = ward.waitingNames;
    return ConditionSheet(
      title: '${ward.name}에 초대하기',
      footer: invite == null
          ? null
          : TwoButtons(
              quiet: _isLinkThere ? '링크 복사' : '코드 복사',
              onQuiet: () => unawaited(
                _isLinkThere
                    ? copyLink(invite.url)
                    : copyText(WardWords.code(invite.code), noun: '코드'),
              ),
              main: '초대 보내기',
              onMain: () => unawaited(_send(ward, invite)),
            ),
      children: [
        if (invite != null) ...[
          WayIn(
            key: ValueKey(invite.url),
            code: BigCode(label: '초대 코드', code: WardWords.code(invite.code)),
            codeLabel: '코드로 보기',
            url: invite.url,
            qrLabel: '병동에 들어오는 QR',
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RecordNote('${DutyWords.date(invite.expiresAt)}까지 유효', top: 0),
              TextButton(
                onPressed: () => unawaited(_renew()),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.secondaryText,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('새 코드로 바꾸기'),
              ),
            ],
          ),
        ] else if (_hasFailed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const RecordNote('초대 코드를 받지 못했어요. 연결을 확인해 주세요.', top: 0),
              const SizedBox(height: 10),
              DutyCardButton(
                icon: Icons.refresh_rounded,
                label: '다시 시도',
                onTap: () => unawaited(_load()),
              ),
            ],
          )
        else
          const SizedBox(
            height: 116,
            child: Center(child: CircularProgressIndicator.adaptive()),
          ),
        if (waiting.isNotEmpty) ...[
          RowsHeading('아직 안 들어온 사람', count: waiting.length),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in waiting.take(_mostNames))
                WardPill(name, isMissing: true),
              if (waiting.length > _mostNames)
                WardPill('외 ${waiting.length - _mostNames}명'),
            ],
          ),
        ],
        RecordNote(
          [
            if (ward.asksFirst)
              ward.me.isOwner
                  ? '들어올 사람은 내가 확인'
                  : '${ward.owner?.name ?? '맡은 사람'}님 확인 후 참여',
            '이름과 근무만 공개',
          ].join(' · '),
          top: 14,
        ),
        const SizedBox(height: 4),
      ],
    );
  });
}
