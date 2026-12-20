import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';

class ListPageIntro extends StatelessWidget {
  final String title;
  final String description;

  /// A way onward that sits at the end of the title's line.
  final Widget? trailing;

  const ListPageIntro({
    super.key,
    required this.title,
    required this.description,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: EdgeInsets.only(
          top: AdaptiveLayout.isWide(context, constraints.maxWidth) ? 8 : 22,
          bottom: 2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (!AdaptiveLayout.isWide(context, constraints.maxWidth)) ...[
              const SizedBox(height: 6),
              Text(
                description,
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
