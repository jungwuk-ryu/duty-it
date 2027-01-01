import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';

/// A place the menu leads to, with a picture of what is there.
class DrawerTile extends StatelessWidget {
  const DrawerTile({
    super.key,
    required this.picture,
    required this.title,
    required this.tint,
    required this.isWide,
    required this.onTap,
  });

  final DecorItem picture;
  final String title;

  /// What its ground has a little of.
  final Color tint;

  /// Whether it has the menu's width, and the picture room beside the name.
  final bool isWide;
  final VoidCallback onTap;

  static const _radius = BorderRadius.all(Radius.circular(24));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color ground(double share) => Color.alphaBlend(
      tint.withValues(alpha: isDark ? share * .8 : share),
      colors.surface,
    );
    final name = Text(
      AppUtils.keepWords(title),
      semanticsLabel: title,
      style: TextStyle(
        color: colors.text,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
        height: 1.3,
      ),
    );
    final art = ItemPicture(
      picture,
      pose: ItemPose.day,
      unit: ItemPicture.unitFor(
        picture.shape(ItemPose.day),
        width: 72,
        height: isWide ? 60 : 72,
        most: 60,
      ),
    );
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: TapScale(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: _radius,
              border: Border.all(color: colors.border.withValues(alpha: .6)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [ground(.1), ground(.26)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
              child: isWide
                  ? Row(
                      children: [
                        Expanded(child: name),
                        const SizedBox(width: 12),
                        art,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        name,
                        const SizedBox(height: 14),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: art,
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
