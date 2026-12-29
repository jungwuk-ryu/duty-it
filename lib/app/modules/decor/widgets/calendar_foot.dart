import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_circle.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_types_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What can be done with the calendar as a whole, under it.
class CalendarFoot extends StatelessWidget {
  const CalendarFoot({super.key, this.legend, this.layers});

  /// In a wide window, what the marks of the month mean and what else it
  /// shows. They stand in one block with the rest there.
  final Widget? legend;
  final Widget? layers;

  static bool get _canShare {
    final service = FriendService.current;
    return service != null &&
        service.isOffered.value &&
        service.links.isOpen.value;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final decor = DecorController.current;
    final space = Get.find<DutySpaceController>();
    if (space.isPainting.value) return const SizedBox.shrink();
    // Sheets are not written on the paper.
    BuildContext page() => Navigator.of(context).context;
    final isDecorating = decor?.isOn.value ?? false;
    // The friend's days hide what is on mine anyway.
    final hasFriend = friendBesideMe() != null;
    final types = _TypesButton(
      onTap: () => unawaited(DutyTypesSheet.show(page())),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, legend == null ? 8 : 6, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: isDecorating
                ? const SizedBox.shrink()
                : Wrap(
                    spacing: 6,
                    children: [
                      if (decor != null && decor.isOffered) ...[
                        FootButton(
                          icon: const DecorIcon(DecorSign.item, size: 17),
                          label: '꾸미기',
                          onTap: decor.start,
                        ),
                        if (!decor.decor.isEmpty && !hasFriend)
                          CleanViewButton(decor),
                      ],
                      if (_canShare)
                        FootButton(
                          icon: const Icon(Icons.ios_share_rounded, size: 16),
                          label: '공유',
                          onTap: () => unawaited(DutyLinkSheet.show(page())),
                        ),
                    ],
                  ),
          ),
          if (legend == null && layers == null)
            types
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (legend case final legend?)
                  Padding(
                    padding: const EdgeInsets.only(right: 9),
                    child: legend,
                  ),
                Row(mainAxisSize: MainAxisSize.min, children: [?layers, types]),
              ],
            ),
        ],
      ),
    );
  });
}

/// Shows the calendar without anything on it, and back.
class CleanViewButton extends StatelessWidget {
  const CleanViewButton(this.decor, {super.key, this.isRound = false});

  final DecorController decor;

  /// For a bar that has no room for its name.
  final bool isRound;

  static const _label = '깔끔 보기';
  static const _icon = Icons.visibility_off_outlined;

  void _switch() {
    final isClean = decor.isClean.value = !decor.isClean.value;
    AppUtils.showSnackBar(
      !isClean
          ? '꾸민 달력으로 돌아왔어요'
          : decor.isNurse
          ? '꾸민 것을 숨겼어요 · 근무만 보여요'
          : '꾸민 것을 숨겼어요',
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final isOn = decor.isClean.value;
    if (!isRound) {
      return FootButton(
        icon: const Icon(_icon, size: 16),
        label: _label,
        isOn: isOn,
        onTap: _switch,
      );
    }
    final colors = context.colors;
    return BarCircle(
      label: _label,
      isOn: isOn,
      onTap: _switch,
      color: isOn ? colors.text : colors.mutedSurface,
      child: Icon(_icon, size: 18, color: isOn ? colors.canvas : colors.text),
    );
  });
}

/// A small pill that is as easy to hit as a large one.
class FootButton extends StatelessWidget {
  const FootButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isOn,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  /// For one that stays pressed.
  final bool? isOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isOn = this.isOn ?? false;
    final ink = isOn ? colors.canvas : colors.text;
    return Semantics(
      button: true,
      toggled: this.isOn,
      enabled: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            decoration: BoxDecoration(
              color: isOn ? colors.text : colors.mutedSurface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: IconTheme.merge(
              data: IconThemeData(color: ink),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  icon,
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypesButton extends StatelessWidget {
  const _TypesButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: '근무 종류',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '근무 종류',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
