import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/pass_link_on.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shows my roster to whoever has its address, without the app.
class DutyLinkSheet extends StatefulWidget {
  const DutyLinkSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const DutyLinkSheet());

  @override
  State<DutyLinkSheet> createState() => _DutyLinkSheetState();
}

class _DutyLinkSheetState extends State<DutyLinkSheet> {
  final _service = Get.find<FriendService>();
  late final _links = _service.links;
  bool _isBusy = false;

  /// How a link that is not open yet will be.
  bool _hidesPast = true;
  bool _showsSleep = true;

  @override
  void initState() {
    super.initState();
    unawaited(_service.loadProfile());
    unawaited(_links.loadDuty());
  }

  Future<bool> _run(Future<RequestResult<Object?>> Function() act) async {
    if (_isBusy) return false;
    setState(() => _isBusy = true);
    final result = await act();
    if (mounted) setState(() => _isBusy = false);
    if (result is! RequestFail) return true;
    AppUtils.showSnackBar(
      result.serverFail?.message ?? '바꾸지 못했어요. 잠시 뒤 다시 해 주세요',
    );
    return false;
  }

  Future<void> _change(
    DutyLink? link, {
    bool? hidesPast,
    bool? showsSleep,
  }) async {
    setState(() {
      _hidesPast = hidesPast ?? link?.hidesPast ?? _hidesPast;
      _showsSleep = showsSleep ?? link?.showsSleep ?? _showsSleep;
    });
    if (link == null) return;
    await _run(
      () => _links.openDuty(hidesPast: _hidesPast, showsSleep: _showsSleep),
    );
  }

  Future<void> _renew() async {
    final isDone = await _run(() async {
      final closed = await _links.closeDuty();
      return closed is RequestFail
          ? closed
          : _links.openDuty(hidesPast: _hidesPast, showsSleep: _showsSleep);
    });
    if (isDone) AppUtils.showSnackBar('새 주소로 바꿨어요. 전 링크는 이제 열리지 않아요');
  }

  Future<void> _close() async {
    if (await _run(_links.closeDuty)) {
      AppUtils.showSnackBar('링크를 닫았어요. 이제 아무도 열 수 없어요');
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final link = _links.duty.value;
    final url = link?.url;
    final open = url == null ? null : link;
    final hidesPast = open?.hidesPast ?? _hidesPast;
    final showsSleep = open?.showsSleep ?? _showsSleep;
    final name = _service.profile.value?.name;
    return ConditionSheet(
      title: '링크로 근무 보여 주기',
      note: '듀잇이 없는 사람도 웹에서 볼 수 있어요',
      isBusy: _isBusy,
      applyLabel: '링크 만들기',
      onApply: url == null
          ? () => unawaited(
              _run(
                () => _links.openDuty(
                  hidesPast: _hidesPast,
                  showsSleep: _showsSleep,
                ),
              ),
            )
          : null,
      footer: url == null
          ? null
          : TwoButtons(
              quiet: '링크 복사',
              onQuiet: () => unawaited(copyLink(url)),
              main: '보내기',
              onMain: () => unawaited(
                sendLink(
                  context,
                  '${name == null ? '내' : '$name님의'} 근무표예요',
                  url,
                ),
              ),
            ),
      children: [
        SettingsCard(
          child: Column(
            children: [
              SettingsToggleTile(
                icon: Icons.history_rounded,
                title: '지난 근무 빼기',
                subtitle: hidesPast
                    ? '오늘부터 다음 달까지 보여요'
                    : '이번 달 1일부터 다음 달까지 보여요',
                checked: hidesPast,
                enabled: !_isBusy,
                onToggle: () => _change(open, hidesPast: !hidesPast),
              ),
              Divider(
                height: 1,
                thickness: 1,
                indent: SettingsTile.textInset,
                color: context.colors.border,
              ),
              SettingsToggleTile(
                icon: Icons.bedtime_outlined,
                title: '자는 시간 보이기',
                subtitle: '나이트 뒤에 자는 때를 알려요',
                checked: showsSleep,
                enabled: !_isBusy,
                onToggle: () => _change(open, showsSleep: !showsSleep),
              ),
            ],
          ),
        ),
        const RecordNote(
          '근무를 고치면 링크에서도 바뀌어요. 주소를 아는 사람은 누구나 볼 수 있고, 개인 일정은 보이지 않아요.',
          top: 14,
        ),
        if (url != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DutyCardButton(
                icon: Icons.autorenew_rounded,
                label: '새 주소로 바꾸기',
                onTap: () => unawaited(_renew()),
              ),
              DutyCardButton(
                icon: Icons.link_off_rounded,
                label: '링크 닫기',
                onTap: () => unawaited(_close()),
              ),
            ],
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  });
}
