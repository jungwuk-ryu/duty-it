import 'dart:async';

import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_care.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_request_card.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/widgets/alert_barrier_look.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Those who asked me to call them when they do not get up, whoever needs it
/// now first.
class WakeRequestsSheet extends StatefulWidget {
  const WakeRequestsSheet({super.key, this.hasAccepted = false});

  /// With [hasAccepted] somebody was told yes just before.
  static Future<void> show(BuildContext context, {bool hasAccepted = false}) {
    final help = WakeHelp.current;
    if (help == null || !help.isSignedIn.value) return Future.value();
    unawaited(help.refreshIfOld());
    // A push about it may be tapped while it is open.
    if (_open case final open?
        when open.mounted &&
            (ModalRoute.of(open.context)?.isCurrent ?? false)) {
      return Future.value();
    }
    return ConditionSheet.show<void>(
      context,
      (_) => WakeRequestsSheet(hasAccepted: hasAccepted),
    );
  }

  static State? _open;

  final bool hasAccepted;

  @override
  State<WakeRequestsSheet> createState() => _WakeRequestsSheetState();
}

class _WakeRequestsSheetState extends State<WakeRequestsSheet>
    with AlertBarrierLook {
  final _help = WakeHelp.current!;

  @override
  bool get asksForAlerts => widget.hasAccepted;

  @override
  void initState() {
    super.initState();
    WakeRequestsSheet._open = this;
  }

  @override
  void dispose() {
    final isLast = identical(WakeRequestsSheet._open, this);
    if (isLast) WakeRequestsSheet._open = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final requests = _help.requests.value;
      final contacts = _help.contacts.value;
      final hasPromised = requests.any((request) => request.isAccepted);
      return ConditionSheet(
        title: '깨워 주기',
        children: [
          if (requests.isEmpty)
            _nobody(
              isKnown: _help.at.value != null,
              isBehind: _help.isBehind.value,
            )
          else if (_help.isBehind.value)
            const RecordNote('인터넷이 안 돼서 전에 받은 내용이에요', top: 0),
          if (alertBarrier != null && hasPromised)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: WakeCare(
                title: '알림이 꺼져 있어요',
                note: '답이 없을 때 알려 드릴 수 없어요',
                action: '켜기',
                onAction: () => unawaited(mendAlertBarrier()),
              ),
            ),
          for (final request in requests)
            WakeRequestCard(
              request,
              key: ValueKey(request.id),
              contact: contacts[request.id],
              now: now,
              margin: const EdgeInsets.only(top: 10),
              onAccepted: () => unawaited(lookForAlertBarrier(asks: true)),
              onLeft: () {
                if (_help.requests.value.isEmpty) Navigator.of(context).pop();
              },
            ),
          if (hasPromised)
            const RecordNote('전화번호는 이 폰에만 저장하고, 서버로 보내지 않아요.', top: 14),
        ],
      );
    }),
  );

  Widget _nobody({required bool isKnown, required bool isBehind}) {
    const padding = EdgeInsets.fromLTRB(12, 20, 12, 24);
    if (isKnown) {
      return const EmptyStateMessage(
        icon: Icons.call_outlined,
        title: '깨워 달라는 부탁이 없어요',
        message: '친구나 같은 병동 사람이 부탁하면 여기에서 답할 수 있어요.',
        padding: padding,
      );
    }
    if (isBehind) {
      return EmptyStateMessage(
        icon: Icons.cloud_off_rounded,
        title: '부탁을 불러오지 못했어요',
        message: '연결을 확인하고 다시 시도해 주세요.',
        actionLabel: '다시 시도',
        onAction: () => unawaited(_help.refresh()),
        padding: padding,
      );
    }
    return const SizedBox(
      height: 180,
      child: Center(child: CircularProgressIndicator.adaptive()),
    );
  }
}
