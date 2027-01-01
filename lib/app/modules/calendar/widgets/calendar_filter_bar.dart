import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Under the month: which colors its marks have, each of which can be taken
/// off it, and whether it keeps to the user's bookmarks.
class CalendarFilterBar extends GetView<CalendarViewController> {
  const CalendarFilterBar({super.key});

  static const _order = [
    CalendarLayer.recruitment,
    CalendarLayer.eventDays,
    CalendarLayer.jobs,
  ];

  @override
  Widget build(BuildContext context) => ClipRect(
    clipper: PaperEdges(isUnder: CalendarPaper.isUnder(context)),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Obx(() {
        final colors = context.colors;
        final bookmarksOnly = controller.showsBookmarksOnly;
        final layers = controller.layers;
        final device = Get.isRegistered<DutySpaceController>()
            ? Get.find<DutySpaceController>().deviceCalendar
            : null;
        return Row(
          children: [
            _Toggle(
              name: '북마크만',
              isOn: bookmarksOnly,
              onTap: controller.toggleBookmarksOnly,
              sign: _Bookmark(isOn: bookmarksOnly),
            ),
            Container(
              width: 1,
              height: 14,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: colors.border,
            ),
            for (final layer in _order)
              _Toggle(
                name: layer.label,
                isOn: layers.contains(layer),
                onTap: () => controller.toggleLayer(layer),
                sign: _Check(isOn: layers.contains(layer), hue: layer.hue),
              ),
            if (device != null)
              _Toggle(
                name: '내 일정',
                isOn: device.isOn,
                onTap: () => unawaited(device.toggle()),
                sign: _Check(isOn: device.isOn, hue: CalendarHue.gray),
              ),
          ],
        );
      }),
    ),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.name,
    required this.isOn,
    required this.onTap,
    required this.sign,
  });

  final String name;
  final bool isOn;
  final VoidCallback onTap;
  final Widget sign;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      enabled: true,
      toggled: isOn,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              sign,
              Text(
                name,
                style: TextStyle(
                  color: isOn ? colors.text : colors.muted,
                  fontSize: 13,
                  fontWeight: isOn ? FontWeight.w700 : FontWeight.w600,
                  letterSpacing: -.2,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A box in the color of the marks, ticked while they are shown.
class _Check extends StatelessWidget {
  const _Check({required this.isOn, required this.hue});

  final bool isOn;
  final CalendarHue hue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = colors.hueText(hue);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        color: isOn
            ? Color.lerp(colors.hueFill(hue), colors.hueInk(hue), .16)
            : ink.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: isOn
              ? ink.withValues(alpha: 0)
              : colors.muted.withValues(alpha: .6),
          width: 1.4,
        ),
      ),
      child: isOn ? Icon(Icons.check_rounded, size: 13, color: ink) : null,
    );
  }
}

/// Filled while only those are shown.
class _Bookmark extends StatelessWidget {
  const _Bookmark({required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return LineIcon(
      LineIcons.bookmark,
      size: 16,
      width: 2.2,
      color: isOn ? colors.accent : colors.muted,
      isFilled: isOn,
    );
  }
}
