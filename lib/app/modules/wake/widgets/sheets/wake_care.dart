import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Something that keeps the phone from ringing as it should, with the button
/// that does something about it.
class WakeCare extends StatelessWidget {
  const WakeCare({
    super.key,
    required this.title,
    required this.note,
    required this.fix,
    required this.onFix,
    this.isOnSky = false,
  });

  final String title;
  final String note;

  /// Null where a button is of no help.
  final WakeFix? fix;
  final ValueChanged<WakeFix> onFix;

  /// Brighter, to stand out from a sky.
  final bool isOnSky;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final ground = isOnSky ? DutySky.warn : duty.warnSurface;
    final ink = isOnSky ? DutySky.onWarn : duty.warnSurfaceInk;
    Text text(String words, double size, FontWeight weight) => Text(
      AppUtils.keepWords(words),
      semanticsLabel: words,
      style: TextStyle(
        color: ink,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: -.2,
        height: 1.45,
      ),
    );
    final words = MergeSemantics(
      child: Row(
        spacing: 9,
        children: [
          Icon(Icons.bolt_rounded, size: 20, color: ink),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text(title, 15, FontWeight.w700),
                text(note, 13, FontWeight.w500),
              ],
            ),
          ),
        ],
      ),
    );
    final fix = this.fix;
    final button = fix == null
        ? null
        : TextButton(
            onPressed: () => onFix(fix),
            style: TextButton.styleFrom(
              backgroundColor: ink,
              foregroundColor: isOnSky ? Colors.white : duty.warnSurface,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 15),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(fix.label, semanticsLabel: '$title, ${fix.label}'),
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(18),
      ),
      child: button == null
          ? words
          : stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [words, button],
            )
          : Row(
              spacing: 10,
              children: [
                Expanded(child: words),
                button,
              ],
            ),
    );
  }
}
