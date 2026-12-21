import 'package:duty_it/app/modules/assistant/widgets/assistant_orb.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:flutter/material.dart';

/// What the assistant is busy with: the working orb and a line of text that
/// shimmers, each new line rising in place of the last.
class ThinkingRow extends StatelessWidget {
  const ThinkingRow({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Semantics(
      liveRegion: true,
      label: text,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: AssistantOrb(
                  size: 18,
                  motion: OrbMotion.thinking,
                  breath: 1.12,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: AnimatedSwitcher(
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 450),
                  switchInCurve: AssistantMotion.arrive,
                  switchOutCurve: Curves.easeOut,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  transitionBuilder: (child, animation) {
                    final entering = child.key == ValueKey(text);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: Offset(0, entering ? .45 : -.3),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: _Shimmer(
                    key: ValueKey(text),
                    still: reduced,
                    base: colors.muted,
                    shine: colors.text,
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Light passing over text, left to right.
class _Shimmer extends StatefulWidget {
  const _Shimmer({
    super.key,
    required this.child,
    required this.base,
    required this.shine,
    this.still = false,
  });

  final Widget child;
  final Color base;
  final Color shine;
  final bool still;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.still) _sweep.repeat();
  }

  @override
  void didUpdateWidget(_Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.still && _sweep.isAnimating) _sweep.stop();
    if (!widget.still && !_sweep.isAnimating) _sweep.repeat();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.still) {
      return DefaultTextStyle.merge(
        style: TextStyle(color: widget.base),
        child: widget.child,
      );
    }
    return AnimatedBuilder(
      animation: _sweep,
      builder: (context, child) {
        // The light crosses from before the left edge to past the right,
        // then rests a moment before crossing again.
        final crossing = (_sweep.value / .6).clamp(0.0, 1.0);
        final position = -1.4 + 2.8 * crossing;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(position - 1.1, 0),
            end: Alignment(position + 1.1, 0),
            colors: [
              widget.base,
              widget.base,
              widget.shine,
              widget.base,
              widget.base,
            ],
            stops: const [0, .38, .5, .62, 1],
          ).createShader(bounds),
          child: child,
        );
      },
      child: DefaultTextStyle.merge(
        style: TextStyle(color: widget.base),
        child: widget.child,
      ),
    );
  }
}
