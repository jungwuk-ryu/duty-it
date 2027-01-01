import 'dart:async';

import 'package:duty_it/app/modules/diary/widgets/diary_divider.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/phone_lock.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// Whether the phone's owner is asked for before the diary opens; while it is
/// locked, the way to open it.
class DiaryLockRow extends StatelessWidget {
  const DiaryLockRow(this.lock, {super.key});

  final DiaryLock lock;

  static const _padding = EdgeInsets.fromLTRB(16, 14, 16, 14);

  Future<void> _turn() async {
    if (await lock.turn(on: !lock.isOn.value)) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final way = lock.way.value;
    final line = _line(way);
    if (way != UnlockWay.faceOff || !lock.isOn.value) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        const DiaryDivider(),
        const Padding(
          padding: _padding,
          child: MarkedLine(
            mark: IconTile(Icons.face_rounded),
            title: 'Face ID로 바로 열기',
            text: '설정에서 듀잇의 Face ID를 켜 주세요',
            button: RecordButton(
              label: '설정',
              spoken: 'Face ID 켜러 설정 열기',
              onTap: openAppSettings,
            ),
          ),
        ),
      ],
    );
  });

  Widget _line(UnlockWay? way) {
    if (lock.isLocked) {
      return Padding(
        padding: _padding,
        child: MarkedLine(
          mark: const IconTile(Icons.lock_outline_rounded),
          title: '일지가 잠겨 있어요',
          text: way == null ? '' : '${way.by} 열려요',
          button: RecordButton(
            label: '열기',
            spoken: '일지 열기',
            onTap: () => unawaited(lock.open()),
          ),
        ),
      );
    }
    if (way == null) {
      return const Padding(
        padding: _padding,
        child: MarkedLine(
          mark: IconTile(Icons.lock_open_rounded),
          title: '누구나 열 수 있어요',
          text: '기기에 화면 잠금을 정하면 일지도 잠겨요',
        ),
      );
    }
    final isOn = lock.isOn.value;
    return MergeSemantics(
      child: Semantics(
        toggled: isOn,
        enabled: true,
        child: SettingsInkWell(
          onTap: () => unawaited(_turn()),
          child: Padding(
            padding: _padding,
            child: MarkedLine(
              mark: IconTile(
                isOn ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
              ),
              title: '${way.by} 열기',
              text: isOn ? '앱을 떠나고 1분이 지나면 다시 잠겨요' : '누구나 열 수 있어요',
              // The row takes the tap and says what it is; the switch only
              // shows it.
              trailing: IgnorePointer(
                child: ExcludeSemantics(
                  child: AppToggleButton(
                    checked: isOn,
                    busy: false,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
