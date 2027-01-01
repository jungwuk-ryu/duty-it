import 'dart:async';

import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Leads to 듀잇 플러스 from the settings, where there is something to say of
/// it.
class PlusGroup extends StatelessWidget {
  const PlusGroup({super.key, this.margin = EdgeInsets.zero});

  /// Around it, as long as it is there.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    if (PlusService.current == null) return const SizedBox.shrink();
    return Obx(() {
      final now = PlusNow.current;
      if (now == null) return const SizedBox.shrink();
      return Padding(
        padding: margin,
        child: SettingsGroup(
          children: [
            SettingsTile(
              mark: const AssistantFace(size: 32, motion: FaceMotion.still),
              title: '듀잇 플러스',
              subtitle: now.line,
              trailing: const SettingsChevron(),
              onTap: () => unawaited(PlusSheet.show(context)),
            ),
          ],
        ),
      );
    });
  }
}
