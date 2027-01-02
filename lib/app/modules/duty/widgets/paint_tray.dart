import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_type_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/tray_frame.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The duties to paint the month with, in the place of the tab bar while the
/// roster is painted.
class PaintTray extends StatelessWidget {
  const PaintTray({super.key});

  Future<void> _change(BuildContext context, DutyType type) async {
    await DutyTypeSheet.edit(context, type);
    Get.find<DutySpaceController>().recheckBrush(type.id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final space = Get.find<DutySpaceController>();
    final store = Get.find<DutyStore>();
    return TrayFrame(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
        child: Obx(() {
          final brush = space.brush.value;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '칸을 누르거나 쓸어서 칠하기',
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '되돌리기',
                      onPressed: space.canUndo ? space.undo : null,
                      icon: const Icon(Icons.undo_rounded, size: 22),
                      color: colors.text,
                      disabledColor: colors.disabled,
                    ),
                    TrayDoneButton(onTap: space.stopPainting),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      child: Row(
                        spacing: 2,
                        children: [
                          for (final type in store.roster.value.usable)
                            DutyBrush(
                              type: type,
                              isSelected: type.id == brush,
                              onTap: () => space.brush.value = type.id,
                              onHold: () => unawaited(_change(context, type)),
                            ),
                          _AddType(space: space),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: DutyBrush(
                      type: null,
                      isSelected: brush == null,
                      onTap: () => space.brush.value = null,
                    ),
                  ),
                ],
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// Makes a duty the list does not have yet and takes it up as the brush.
class _AddType extends StatelessWidget {
  const _AddType({required this.space});

  final DutySpaceController space;

  Future<void> _add(BuildContext context) async {
    final id = await DutyTypeSheet.create(context);
    if (id != null) space.brush.value = id;
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '근무 종류 추가',
    onPressed: () => unawaited(_add(context)),
    icon: Icon(Icons.add_rounded, color: context.colors.secondaryText),
    constraints: const BoxConstraints.tightFor(width: 46, height: 46),
  );
}
