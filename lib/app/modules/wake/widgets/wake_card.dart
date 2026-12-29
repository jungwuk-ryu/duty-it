import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';

/// The colors over the window. It is a room at night, whatever the phone is
/// set to.
abstract final class WakeColors {
  static const card = Color(0xDB12152A);
  static const hairline = Color(0x29FFFFFF);
  static const quiet = Color(0xCCFFFFFF);
  static const tile = Color(0x1AFFFFFF);
  static const track = Color(0x29FFFFFF);
  static const ink = Color(0xFF15172A);
  static const lamp = Color(0xFFFFC76B);
  static const right = Color(0xFF1FAF78);
  static const wrong = Color(0xFFFFC9A8);
  static const awake = Color(0xFF6FE3B4);
}

/// The card at the foot of a ringing alarm. What is on it changes as somebody
/// goes on.
class WakeFrame extends StatelessWidget {
  const WakeFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: WakeColors.card,
      borderRadius: BorderRadius.circular(32),
      border: Border.all(color: WakeColors.hairline, width: .5),
      boxShadow: const [
        BoxShadow(
          color: Color(0x59040614),
          offset: Offset(0, 18),
          blurRadius: 40,
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: AppAnimatedSize(child: child),
    ),
  );
}

/// What is the matter, and the way out of it.
class WakeCard extends StatelessWidget {
  const WakeCard({
    super.key,
    required this.title,
    required this.children,
    this.note,
    this.noteColor = WakeColors.quiet,
  });

  /// What the note says once a mission is done.
  static const done = '됐어요';

  final String title;
  final String? note;
  final Color noteColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(
          AppUtils.keepWords(title),
          semanticsLabel: title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -.8,
            height: 1.32,
          ),
        ),
      ),
      if (note case final note?) ...[
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            style: TextStyle(
              color: noteColor,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: -.2,
              height: 1.5,
            ),
          ),
        ),
      ],
      ...children,
    ],
  );
}

/// The one thing to do now.
class WakeButton extends StatelessWidget {
  const WakeButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Semantics(
      button: true,
      enabled: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final icon?) ...[
                Icon(
                  icon,
                  size: 20,
                  color: WakeColors.ink,
                  applyTextScaling: true,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: WakeColors.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// What one may do instead, next to each other.
class WakeAsides extends StatelessWidget {
  const WakeAsides({super.key, required this.children});

  final List<WakeAside> children;

  @override
  Widget build(BuildContext context) => children.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [for (final child in children) Expanded(child: child)],
          ),
        );
}

class WakeAside extends StatelessWidget {
  const WakeAside({
    super.key,
    required this.label,
    required this.onTap,
    this.time,
  });

  final String label;

  /// When that will be.
  final String? time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
    child: Text.rich(
      TextSpan(
        text: label,
        children: [
          if (time case final time?)
            TextSpan(
              text: ' $time',
              style: const TextStyle(color: Color(0xBFFFFFFF)),
            ),
        ],
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: -.3,
        height: 1.3,
      ),
    ),
  );
}

/// Times of the day that begins, side by side.
class WakeTimes extends StatelessWidget {
  const WakeTimes({super.key, required this.times});

  final List<(String time, String of)> times;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      spacing: 8,
      children: [
        for (final (time, of) in times)
          Expanded(
            child: MergeSemantics(
              child: Container(
                padding: const EdgeInsets.fromLTRB(4, 11, 4, 10),
                decoration: BoxDecoration(
                  color: WakeColors.tile,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        time,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.7,
                          height: 1.3,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Text(
                      of,
                      style: const TextStyle(
                        color: WakeColors.quiet,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
