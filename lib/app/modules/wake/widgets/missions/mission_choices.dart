import 'dart:async';

import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:flutter/material.dart';

/// Four to choose from. A wrong one shakes its head and rests for a moment.
class MissionChoices<T> extends StatefulWidget {
  const MissionChoices({
    super.key,
    required this.options,
    required this.answer,
    required this.isDone,
    required this.height,
    required this.onRight,
    required this.onWrong,
    required this.builder,
    this.onRecovered,
  });

  final List<T> options;
  final T answer;
  final bool isDone;
  final double height;
  final VoidCallback onRight;
  final VoidCallback onWrong;
  final VoidCallback? onRecovered;
  final Widget Function(T option) builder;

  @override
  State<MissionChoices<T>> createState() => _MissionChoicesState<T>();
}

class _MissionChoicesState<T> extends State<MissionChoices<T>>
    with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  T? _wrong;
  Timer? _rest;

  static final _sway = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -7), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -7, end: 6), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 6, end: -4), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -4, end: 0), weight: 2),
    TweenSequenceItem(tween: ConstantTween(0), weight: 2),
  ]);

  @override
  void dispose() {
    _rest?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _pick(T option) {
    if (widget.isDone || _wrong != null) return;
    if (option == widget.answer) return widget.onRight();
    setState(() => _wrong = option);
    if (!MediaQuery.disableAnimationsOf(context)) {
      unawaited(_shake.forward(from: 0));
    }
    _rest = Timer(_shake.duration!, () {
      setState(() => _wrong = null);
      widget.onRecovered?.call();
    });
    widget.onWrong();
  }

  @override
  Widget build(BuildContext context) {
    // Large letters need the room of two.
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13.5 ? 2 : 4;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        spacing: 8,
        children: [
          for (var at = 0; at < widget.options.length; at += columns)
            Row(
              spacing: 8,
              children: [
                for (final option in widget.options.skip(at).take(columns))
                  Expanded(child: _tile(option)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _tile(T option) {
    final isWrong = option == _wrong;
    final isRight = widget.isDone && option == widget.answer;
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(isWrong ? _sway.evaluate(_shake) : 0, 0),
        child: child,
      ),
      child: Material(
        color: isRight
            ? WakeColors.right
            : isWrong
            ? const Color(0x40FF8A5C)
            : WakeColors.tile,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          enabled: true,
          child: InkWell(
            onTap: () => _pick(option),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.height),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Center(heightFactor: 1, child: widget.builder(option)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
