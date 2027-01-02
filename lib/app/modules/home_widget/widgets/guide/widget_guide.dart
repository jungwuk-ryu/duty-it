import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/guide_phone.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Plays how something is done on a phone, one step after the other, and then
/// rests on how it ends. Each step can be looked at again.
class WidgetGuide extends StatefulWidget {
  const WidgetGuide({
    super.key,
    required this.steps,
    required this.builder,
    this.wallpaper,
  });

  final List<String> steps;

  /// What is on the phone at a moment; each step takes up one.
  final Widget Function(BuildContext context, double at) builder;
  final List<Color>? wallpaper;

  @override
  State<WidgetGuide> createState() => _WidgetGuideState();
}

class _WidgetGuideState extends State<WidgetGuide>
    with SingleTickerProviderStateMixin {
  /// The last step but for an extra one is where most happens.
  static const _times = [2600, 3000, 5200, 2600];

  late final _play = AnimationController(vsync: this);
  late int _step = 0;

  /// Nobody is hurried along who does not want things to move.
  bool get _isStill => DuoMotion.durationOf(context) == Duration.zero;
  bool _hasBegun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasBegun) return;
    _hasBegun = true;
    if (_isStill) {
      _play.value = 1;
    } else {
      unawaited(_playFrom(0));
    }
  }

  Future<void> _playFrom(int step) async {
    for (var next = step; next < widget.steps.length; next++) {
      if (!mounted) return;
      if (next != _step) setState(() => _step = next);
      _play.duration = Duration(milliseconds: _times[next % _times.length]);
      try {
        await _play.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) setState(() {});
  }

  void _show(int step) {
    HapticFeedback.selectionClick();
    if (_isStill) {
      setState(() => _step = step);
    } else {
      _play.stop();
      unawaited(_playFrom(step));
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  bool get _isOver =>
      _step == widget.steps.length - 1 && _play.isCompleted && !_isStill;

  @override
  Widget build(BuildContext context) {
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final room = MediaQuery.sizeOf(context).height * .48;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: math.min(GuidePhone.size.height, room),
            child: FittedBox(
              child: GuidePhone(
                wallpaper:
                    widget.wallpaper ??
                    (isDark
                        ? const [Color(0xFF26304F), Color(0xFF4B3F66)]
                        : const [Color(0xFF9CB8F0), Color(0xFFD9B7E4)]),
                child: MediaQuery.withNoTextScaling(
                  child: AnimatedBuilder(
                    animation: _play,
                    builder: (context, _) =>
                        widget.builder(context, _step + _play.value),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        for (final (index, step) in widget.steps.indexed)
          _Step(
            number: index + 1,
            text: step,
            isOn: index == _step,
            progress: _play,
            onTap: () => _show(index),
          ),
        // Keeps its place, so that nothing moves when it comes.
        Visibility.maintain(
          visible: _isOver,
          child: TextButton.icon(
            onPressed: () => _show(0),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: context.colors.secondaryText,
            ),
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: const Text(
              '다시 보기',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

/// What to do, with how far it has been shown.
class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.text,
    required this.isOn,
    required this.progress,
    required this.onTap,
  });

  final int number;
  final String text;
  final bool isOn;
  final Animation<double> progress;
  final VoidCallback onTap;

  static const _circle = 26.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: isOn,
      label: '$number단계, $text',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              SizedBox.square(
                dimension: _circle,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: isOn
                            ? colors.accentSurface
                            : colors.mutedSurface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '$number',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: isOn ? colors.accent : colors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (isOn)
                      AnimatedBuilder(
                        animation: progress,
                        builder: (context, _) => CircularProgressIndicator(
                          value: progress.value,
                          strokeWidth: 2,
                          color: colors.accent,
                          backgroundColor: Colors.transparent,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppUtils.keepWords(text),
                  style: TextStyle(
                    color: isOn ? colors.text : colors.muted,
                    fontSize: 15,
                    fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -.2,
                    height: 1.4,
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
