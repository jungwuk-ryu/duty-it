import 'dart:async';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/warning_card.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// Keeps the next duty among an Android phone's notifications, and shows how
/// it looks there.
class PinnedDutyCard extends StatefulWidget {
  const PinnedDutyCard(this.service, {super.key});

  final HomeWidgetService service;

  @override
  State<PinnedDutyCard> createState() => _PinnedDutyCardState();
}

class _PinnedDutyCardState extends State<PinnedDutyCard> {
  late final AppLifecycleListener _lifecycle;

  /// Whether the phone's settings keep it from being seen.
  bool _isBlocked = false;

  HomeWidgetService get _service => widget.service;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _look);
    unawaited(_look());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final isBlocked = await _service.platform.isNoticeBlocked();
    if (mounted) setState(() => _isBlocked = isBlocked);
  }

  Future<void> _toggle() async {
    final pins = !_service.pinsDuty.value;
    // Newer phones ask before an app's first notification.
    if (pins) await Permission.notification.request();
    if (!await _service.setPinsDuty(pins)) return;
    await _look();
    if (!mounted || pins && _isBlocked) return;
    if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
    AppUtils.showSnackBar(pins ? '알림창에 근무를 고정했어요' : '고정을 껐어요');
  }

  @override
  Widget build(BuildContext context) => SettingsCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: PreviewStage(
            child: Obx(() {
              final duties = DutyStore.current;
              return DutyNoticePreview(
                roster: duties?.roster.value ?? DutyRoster.empty,
                timing: duties?.timing.value ?? const DutyTiming(),
                now: _service.readNow(),
              );
            }),
          ),
        ),
        Obx(() {
          final isOn = _service.pinsDuty.value;
          return Column(
            children: [
              SettingsToggleTile(
                icon: Icons.push_pin_outlined,
                title: '알림창에 근무 고정하기',
                subtitle: '다음 근무가 하루 내내 알림창에 보여요',
                checked: isOn,
                onToggle: _toggle,
              ),
              if (isOn && _isBlocked)
                WarningCard(
                  title: '듀잇 알림이 꺼져 있어요',
                  note: '켜면 알림창에 바로 보여요',
                  action: '설정 열기',
                  onAction: _service.platform.openNoticeSettings,
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                ),
            ],
          );
        }),
      ],
    ),
  );
}
