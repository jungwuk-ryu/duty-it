import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Tells of 듀잇 플러스 where somebody uses what it brings more of.
class PlusBox extends StatelessWidget {
  const PlusBox({super.key, this.margin = EdgeInsets.zero});

  /// Around it, as long as it is there.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    if (PlusService.current == null) return const SizedBox.shrink();
    return Obx(() {
      final now = PlusNow.current;
      if (now == null) return const SizedBox.shrink();
      final colors = context.colors;
      final isThere = now.standing != PlusStanding.without || now.hold != null;
      return Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: MarkedLine(
          mark: const AssistantFace(size: 28, motion: FaceMotion.still),
          title: isThere
              ? '듀잇 플러스'
              : '스티커 ${now.plan.itemSlots}칸, AI 하루 ${now.plan.dailyQuestions}번',
          text: isThere ? now.line : '듀잇 플러스 · ${now.perMonth}',
          button: TextButton(
            onPressed: () => unawaited(PlusSheet.show(context)),
            style: TextButton.styleFrom(
              foregroundColor: colors.text,
              backgroundColor: colors.surface,
              minimumSize: const Size(56, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text('보기', semanticsLabel: '듀잇 플러스 보기'),
          ),
        ),
      );
    });
  }
}
