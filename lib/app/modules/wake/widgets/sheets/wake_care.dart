import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Something that keeps an alarm or a call for help from getting through, with
/// the button that does something about it.
class WakeCare extends StatelessWidget {
  const WakeCare({
    super.key,
    required this.title,
    required this.note,
    required this.action,
    required this.onAction,
    this.isOnSky = false,
  });

  final String title;
  final String note;

  /// What the button does about it. Null where one is of no help.
  final String? action;
  final VoidCallback onAction;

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
    final action = this.action;
    final button = action == null
        ? null
        : TextButton(
            onPressed: onAction,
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
            child: Text(action, semanticsLabel: '$title, $action'),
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
