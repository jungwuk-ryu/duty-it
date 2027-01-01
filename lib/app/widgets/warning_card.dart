import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// What somebody is to know before they go on.
class WarningCard extends StatelessWidget {
  const WarningCard({
    super.key,
    required this.title,
    required this.note,
    this.action,
    this.onAction,
    this.margin = EdgeInsets.zero,
  });

  final String title;
  final String note;

  /// What helps, if anything does.
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    TextStyle style(double size, FontWeight weight) => TextStyle(
      color: duty.warnSurfaceInk,
      fontSize: size,
      fontWeight: weight,
      height: 1.4,
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: margin,
        padding: EdgeInsets.fromLTRB(14, 10, action == null ? 14 : 10, 10),
        decoration: BoxDecoration(
          color: duty.warnSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppUtils.keepWords(title),
                    semanticsLabel: title,
                    style: style(13, FontWeight.w800),
                  ),
                  Text(
                    AppUtils.keepWords(note),
                    semanticsLabel: note,
                    style: style(12, FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (action case final action?)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  backgroundColor: duty.warnSurfaceInk,
                  foregroundColor: duty.warnSurface,
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: FontFamily.pretendard,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(action),
              ),
          ],
        ),
      ),
    );
  }
}
