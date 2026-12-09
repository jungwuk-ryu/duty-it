import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the month shows: only the user's bookmarks or everything, and which
/// kinds of dates.
///
/// Its toggles are quiet, filled when on and outlined when off, so that the
/// month's own colors, red above all for deadlines, keep their meaning.
class CalendarFilterBar extends GetView<CalendarViewController> {
  const CalendarFilterBar({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget toggle({
      required String name,
      required bool on,
      required VoidCallback onTap,
      String? icon,
      Color? iconColor,
    }) => CategoryTag(
      compact: true,
      name: name,
      isSelected: on,
      imageAsset: icon,
      imageColor: iconColor ?? colors.text,
      backgroundColor: on ? colors.mutedSurface : AppColors.transparent,
      borderColor: on ? null : colors.border,
      textColor: on ? colors.text : colors.muted,
      onTap: onTap,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Obx(() {
        final bookmarksOnly = controller.showsBookmarksOnly;
        final layers = controller.layers;
        return Row(
          children: [
            toggle(
              name: '북마크만',
              on: bookmarksOnly,
              icon: Assets.icons.bookmark.path,
              iconColor: bookmarksOnly ? colors.accent : colors.muted,
              onTap: controller.toggleBookmarksOnly,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 1,
                height: 16,
                child: ColoredBox(color: colors.border),
              ),
            ),
            for (final (index, layer) in CalendarLayer.values.indexed) ...[
              if (index > 0) const SizedBox(width: 6),
              toggle(
                name: layer.label,
                on: layers.contains(layer),
                icon: layers.contains(layer) ? Assets.icons.check.path : null,
                onTap: () => controller.toggleLayer(layer),
              ),
            ],
          ],
        );
      }),
    );
  }
}
