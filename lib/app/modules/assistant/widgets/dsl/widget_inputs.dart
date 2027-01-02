import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The label over an input.
class _InputLabel extends StatelessWidget {
  const _InputLabel(this.text, {this.trailing});

  final String? text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final label = text?.trim();
    if ((label == null || label.isEmpty) && trailing == null) {
      return const SizedBox.shrink();
    }
    final colors = AssistantColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              label ?? '',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
                color: colors.secondary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

double? _number(Object? value) => switch (value) {
  final num number when number.isFinite => number.toDouble(),
  final String text => double.tryParse(text.trim()),
  _ => null,
};

/// How many places [step] has after the point, to round values to.
int _places(double step) {
  final text = WidgetExpressions.formatNumber(step);
  final dot = text.indexOf('.');
  return dot < 0 ? 0 : math.min(text.length - dot - 1, 6);
}

double _round(double value, int places) {
  final scale = math.pow(10, places);
  return (value * scale).roundToDouble() / scale;
}

/// [value] to [places], or, when it sits between steps, as it is, so that
/// it reads as the numbers worked out from it do.
String _shownValue(double value, int places) {
  final rounded = _round(value, places);
  return WidgetExpressions.formatNumber(
    rounded == value ? rounded : _round(value, math.max(places, 2)),
  );
}

/// One answer or several, as chips, a segmented control or a list.
class WidgetChoice extends StatelessWidget {
  const WidgetChoice({super.key, required this.node, required this.runtime});

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  Widget build(BuildContext context) {
    final bind = asText(node['bind']) ?? '';
    final multiple = asBool(node['multiple']) ?? false;
    final options = [
      for (final raw in asJsonList(node['options']))
        if (asJsonMap(raw) case final option?)
          (
            asText(option['label']) ?? '',
            WidgetExpressions.normalize(option['value']),
          ),
    ];
    if (options.isEmpty) return const SizedBox.shrink();
    final current = runtime.value(bind);
    final chosen = multiple ? asJsonList(current) : const <Object?>[];
    bool isChosen(Object? value) => multiple
        ? chosen.any((item) => WidgetExpressions.valueEquals(item, value))
        : WidgetExpressions.valueEquals(current, value);

    void pick(Object? value) {
      HapticFeedback.selectionClick();
      if (!multiple) {
        runtime.set(bind, value);
        return;
      }
      final next = [
        for (final item in chosen)
          if (!WidgetExpressions.valueEquals(item, value)) item,
      ];
      if (next.length == chosen.length) next.add(value);
      runtime.set(bind, next);
    }

    var style = asText(node['style']);
    if (style == 'buttons' && (multiple || options.length > 4)) style = 'chips';
    style ??=
        options.length <= 4 &&
            !multiple &&
            options.every((o) => o.$1.length <= 8)
        ? 'buttons'
        : 'chips';
    final label = asText(node['label']);
    final Widget body = switch (style) {
      'buttons' => _Segments(
        options: options,
        isChosen: isChosen,
        onPick: pick,
      ),
      'radio' => _RadioList(
        options: options,
        isChosen: isChosen,
        onPick: pick,
        multiple: multiple,
      ),
      _ => _Chips(
        options: options,
        isChosen: isChosen,
        onPick: pick,
        multiple: multiple,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_InputLabel(label), body],
    );
  }
}

typedef _Options = List<(String, Object?)>;

class _Chips extends StatelessWidget {
  const _Chips({
    required this.options,
    required this.isChosen,
    required this.onPick,
    required this.multiple,
  });

  final _Options options;
  final bool Function(Object? value) isChosen;
  final void Function(Object? value) onPick;
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (label, value) in options)
          Builder(
            builder: (context) {
              final on = isChosen(value);
              return Semantics(
                button: true,
                selected: on,
                checked: multiple ? on : null,
                label: label,
                onTap: () => onPick(value),
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => onPick(value),
                  child: AnimatedContainer(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: AssistantMotion.press,
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: EdgeInsets.fromLTRB(on ? 10 : 14, 8, 14, 8),
                    decoration: BoxDecoration(
                      color: on ? colors.accentSurface : colors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: on ? colors.accent : colors.cardBorder,
                        width: on ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppAnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          alignment: Alignment.center,
                          curve: AssistantMotion.press,
                          child: on
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: colors.accentInk,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              fontWeight: on
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: on ? colors.accentInk : colors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// A segmented control whose marker slides to the chosen answer.
class _Segments extends StatelessWidget {
  const _Segments({
    required this.options,
    required this.isChosen,
    required this.onPick,
  });

  final _Options options;
  final bool Function(Object? value) isChosen;
  final void Function(Object? value) onPick;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    final selected = options.indexWhere((option) => isChosen(option.$2));
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / options.length;
          return Stack(
            children: [
              if (selected >= 0)
                AnimatedPositioned(
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: AssistantMotion.arrive,
                  left: width * selected,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: colors.softShadow,
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final (index, (label, value)) in options.indexed)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: index == selected,
                        label: label,
                        onTap: () => onPick(value),
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onPick(value),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Center(
                              heightFactor: 1,
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: index == selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: index == selected
                                      ? colors.text
                                      : colors.muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RadioList extends StatelessWidget {
  const _RadioList({
    required this.options,
    required this.isChosen,
    required this.onPick,
    required this.multiple,
  });

  final _Options options;
  final bool Function(Object? value) isChosen;
  final void Function(Object? value) onPick;
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (label, value)) in options.indexed) ...[
          if (index > 0) const SizedBox(height: 6),
          Builder(
            builder: (context) {
              final on = isChosen(value);
              return Semantics(
                button: true,
                selected: on,
                checked: multiple ? on : null,
                inMutuallyExclusiveGroup: multiple ? null : true,
                label: label,
                onTap: () => onPick(value),
                excludeSemantics: true,
                child: Pressable(
                  scale: .985,
                  onTap: () => onPick(value),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: on ? colors.accentSurface : colors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: on ? colors.accent : colors.cardBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        _Mark(on: on, round: !multiple),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              fontWeight: on
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: colors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// A radio dot or a check box that fills when on.
class _Mark extends StatelessWidget {
  const _Mark({required this.on, required this.round});

  static const size = 20.0;

  final bool on;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return AnimatedContainer(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
      curve: AssistantMotion.press,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: on ? colors.accent : Colors.transparent,
        shape: round ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: round ? null : BorderRadius.circular(6),
        border: Border.all(
          color: on ? colors.accent : colors.disabled,
          width: 1.6,
        ),
      ),
      child: AnimatedScale(
        scale: on ? 1 : 0,
        duration: reduced ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        child: round
            ? Center(
                child: Container(
                  width: size * .38,
                  height: size * .38,
                  decoration: BoxDecoration(
                    color: colors.dark ? colors.canvas : Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              )
            : Icon(
                Icons.check_rounded,
                size: size * .75,
                color: colors.dark ? colors.canvas : Colors.white,
              ),
      ),
    );
  }
}

class WidgetToggle extends StatelessWidget {
  const WidgetToggle({super.key, required this.node, required this.runtime});

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final bind = asText(node['bind']) ?? '';
    final on = WidgetExpressions.truthy(runtime.value(bind));
    final label = asText(node['label']) ?? '';
    void flip() {
      HapticFeedback.selectionClick();
      runtime.set(bind, !on);
    }

    return Semantics(
      // A switch of its own, not the whole answer around it, and said
      // outright to be usable: one that does not say so reads as turned off
      // for good.
      container: true,
      enabled: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      onTap: flip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: flip,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: colors.text,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Switch.adaptive(
                value: on,
                activeTrackColor: colors.accent,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  runtime.set(bind, value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WidgetSlider extends StatelessWidget {
  const WidgetSlider({super.key, required this.node, required this.runtime});

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final bind = asText(node['bind']) ?? '';
    var min = _number(node['min']) ?? 0;
    var max = _number(node['max']) ?? 100;
    if (max < min) (min, max) = (max, min);
    if (max == min) max = min + 1;
    final given = _number(node['step']);
    // Between whole numbers ten or more apart, a slider without a step
    // moves by ones: hours and kilograms, not 4.61 of them.
    final whole = min == min.roundToDouble() && max == max.roundToDouble();
    final step = given != null && given > 0
        ? given
        : (whole && max - min >= 10 ? 1.0 : null);
    final places = step != null ? _places(step) : 2;
    final divisions = step != null ? ((max - min) / step).round() : null;
    final value = (_number(runtime.value(bind)) ?? min)
        .clamp(min, max)
        .toDouble();
    final unit = asText(node['unit']) ?? '';
    final shown = '${_shownValue(value, places)}$unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InputLabel(
          asText(node['label']),
          trailing: Text(
            shown,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: colors.accentInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        // The thumb grows when held, so no halo: the track then runs to the
        // edges of the label above, and the height keeps a finger's room.
        SizedBox(
          height: 44,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: colors.accent,
              inactiveTrackColor: colors.fill,
              thumbColor: colors.surface,
              overlayShape: SliderComponentShape.noOverlay,
              thumbShape: const _Thumb(),
              showValueIndicator: ShowValueIndicator.never,
              tickMarkShape: SliderTickMarkShape.noTickMark,
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions != null && divisions > 0 && divisions <= 1000
                  ? divisions
                  : null,
              semanticFormatterCallback: (value) =>
                  '${_shownValue(value, places)}$unit',
              onChanged: (next) {
                final rounded = _round(next, places);
                if (divisions != null &&
                    divisions <= 60 &&
                    rounded != _round(value, places)) {
                  HapticFeedback.selectionClick();
                }
                runtime.set(bind, rounded);
              },
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '${WidgetExpressions.formatNumber(min)}$unit',
                style: AssistantText.caption(colors),
              ),
            ),
            Flexible(
              child: Text(
                '${WidgetExpressions.formatNumber(max)}$unit',
                textAlign: TextAlign.end,
                style: AssistantText.caption(colors),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Thumb extends SliderComponentShape {
  const _Thumb();

  static const _radius = 12.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(_radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final radius = _radius + 2 * activationAnimation.value;
    canvas.drawCircle(
      center + const Offset(0, 1.5),
      radius,
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = sliderTheme.thumbColor ?? Colors.white,
    );
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = sliderTheme.activeTrackColor ?? Colors.red,
    );
  }
}

/// A number typed in, or stepped with − and +, held down to keep stepping.
class WidgetNumberInput extends StatefulWidget {
  const WidgetNumberInput({
    super.key,
    required this.node,
    required this.runtime,
  });

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  State<WidgetNumberInput> createState() => _WidgetNumberInputState();
}

class _WidgetNumberInputState extends State<WidgetNumberInput> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  int _resets = 0;
  bool _outOfRange = false;
  Timer? _repeat;

  /// The number this field last gave the widget, or last showed from it.
  double? _pushed;

  String get _bind => asText(widget.node['bind']) ?? '';
  double? get _min => _number(widget.node['min']);
  double? get _max => _number(widget.node['max']);

  double get _step {
    final step = _number(widget.node['step']);
    return step == null || step <= 0 ? 1 : step;
  }

  int get _decimals =>
      _number(widget.node['step']) == null ? 6 : _places(_step);

  double? get _current => _number(widget.runtime.value(_bind));

  @override
  void initState() {
    super.initState();
    _resets = widget.runtime.resets;
    _pushed = _current;
    _controller = TextEditingController(text: _format(_pushed));
    _focus.addListener(_onFocus);
  }

  String _format(double? value) => value == null
      ? ''
      : WidgetExpressions.formatNumber(_round(value, _decimals));

  bool _same(double? a, double? b) => a == null || b == null
      ? a == b
      : _round(a, _decimals) == _round(b, _decimals);

  void _show(double? value) {
    final text = _format(value);
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void didUpdateWidget(WidgetNumberInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reset = widget.runtime.resets != _resets;
    _resets = widget.runtime.resets;
    final value = _current;
    // Follows a reset, or a number set elsewhere such as by a button, and
    // otherwise leaves what is being typed alone.
    if (reset || !_same(value, _pushed)) {
      _pushed = value;
      _show(value);
      _outOfRange = false;
    }
  }

  void _give(double? value) {
    _pushed = value;
    widget.runtime.set(_bind, value);
  }

  void _onFocus() {
    if (_focus.hasFocus) return;
    // Leaving the field settles it on a number in range.
    final typed = double.tryParse(_controller.text.trim());
    final settled = typed == null ? _current : _clamp(typed);
    _give(settled);
    _show(settled);
    if (_outOfRange) setState(() => _outOfRange = false);
  }

  double _clamp(double value) {
    var result = value;
    final min = _min;
    final max = _max;
    if (min != null && result < min) result = min;
    if (max != null && result > max) result = max;
    return _round(result, _decimals);
  }

  void _typed(String text) {
    final typed = double.tryParse(text.trim());
    final inRange = typed == null || _clamp(typed) == _round(typed, _decimals);
    if (typed != null && inRange) _give(_round(typed, _decimals));
    if (_outOfRange == inRange) setState(() => _outOfRange = !inRange);
  }

  bool _canStep(int direction) {
    final value = _current ?? _min ?? 0;
    if (direction > 0) return _max == null || value < _max!;
    return _min == null || value > _min!;
  }

  void _stepBy(int direction) {
    if (!_canStep(direction)) {
      _repeat?.cancel();
      return;
    }
    final next = _clamp((_current ?? _min ?? 0) + _step * direction);
    HapticFeedback.selectionClick();
    _give(next);
    _show(next);
    if (_outOfRange) setState(() => _outOfRange = false);
  }

  void _hold(int direction) {
    _repeat?.cancel();
    var ticks = 0;
    _repeat = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted) {
        _repeat?.cancel();
        return;
      }
      ticks++;
      // Starts slowly, then speeds up.
      if (ticks < 6 && ticks.isOdd) return;
      _stepBy(direction);
    });
  }

  @override
  void dispose() {
    _repeat?.cancel();
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final unit = asText(widget.node['unit'])?.trim() ?? '';
    final min = _min;
    final max = _max;
    final range = switch ((min, max)) {
      (final low?, final high?) =>
        '${WidgetExpressions.formatNumber(low)}~${WidgetExpressions.formatNumber(high)}$unit 사이로 입력해 주세요',
      (final low?, null) =>
        '${WidgetExpressions.formatNumber(low)}$unit 이상으로 입력해 주세요',
      (null, final high?) =>
        '${WidgetExpressions.formatNumber(high)}$unit 이하로 입력해 주세요',
      _ => '',
    };
    Widget stepButton(IconData icon, int direction, String label) {
      final enabled = _canStep(direction);
      return Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: GestureDetector(
          onTap: enabled ? () => _stepBy(direction) : null,
          onLongPressStart: enabled ? (_) => _hold(direction) : null,
          onLongPressEnd: (_) => _repeat?.cancel(),
          onLongPressCancel: () => _repeat?.cancel(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(11),
              boxShadow: enabled ? colors.softShadow : null,
            ),
            child: Icon(
              icon,
              size: 20,
              color: enabled ? colors.text : colors.disabled,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InputLabel(asText(widget.node['label'])),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.fill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _outOfRange
                  ? colors.tone('danger').$1
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              stepButton(Icons.remove_rounded, -1, '줄이기'),
              Expanded(
                child: TextField(
                  cursorOpacityAnimates: false,
                  controller: _controller,
                  focusNode: _focus,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: true,
                    signed: (min ?? 0) < 0,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
                  ],
                  textInputAction: TextInputAction.done,
                  onChanged: _typed,
                  onTapOutside: (_) => _focus.unfocus(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: colors.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    suffixText: unit.isEmpty ? null : unit,
                    suffixStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.muted,
                    ),
                  ),
                ),
              ),
              stepButton(Icons.add_rounded, 1, '늘리기'),
            ],
          ),
        ),
        AppAnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: AssistantMotion.press,
          alignment: Alignment.topLeft,
          child: _outOfRange && range.isNotEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    range,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.tone('danger').$1,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class WidgetTextInput extends StatefulWidget {
  const WidgetTextInput({super.key, required this.node, required this.runtime});

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  State<WidgetTextInput> createState() => _WidgetTextInputState();
}

class _WidgetTextInputState extends State<WidgetTextInput> {
  late final TextEditingController _controller;
  int _resets = 0;

  String get _bind => asText(widget.node['bind']) ?? '';
  String get _value => WidgetExpressions.stringify(widget.runtime.value(_bind));

  @override
  void initState() {
    super.initState();
    _resets = widget.runtime.resets;
    _controller = TextEditingController(text: _value);
  }

  @override
  void didUpdateWidget(WidgetTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follows a reset or a button that sets the text.
    final value = _value;
    if (widget.runtime.resets != _resets || _controller.text != value) {
      _resets = widget.runtime.resets;
      if (_controller.text != value) {
        _controller.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final multiline = asBool(widget.node['multiline']) ?? false;
    final maxLength = (asInt(widget.node['maxLength']) ?? 500).clamp(1, 2000);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.cardBorder),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InputLabel(asText(widget.node['label'])),
        TextField(
          cursorOpacityAnimates: false,
          controller: _controller,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 8 : 1,
          inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
          textInputAction: multiline
              ? TextInputAction.newline
              : TextInputAction.done,
          onChanged: (text) => widget.runtime.set(_bind, text),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          style: TextStyle(fontSize: 15, height: 1.5, color: colors.text),
          cursorColor: colors.accent,
          decoration: InputDecoration(
            hintText: asText(widget.node['placeholder']),
            hintStyle: TextStyle(fontSize: 15, color: colors.disabled),
            filled: true,
            fillColor: colors.surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: BorderSide(color: colors.accent, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Things to tick off, with how many are done.
class WidgetChecklist extends StatelessWidget {
  const WidgetChecklist({super.key, required this.node, required this.runtime});

  final Map<String, dynamic> node;
  final WidgetRuntime runtime;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    final bind = asText(node['bind']) ?? '';
    final items = [
      for (final (index, raw) in asJsonList(node['items']).indexed)
        if (asJsonMap(raw) case final item?)
          (
            asText(item['id']) ?? 'c${index + 1}',
            asText(item['label']) ?? '',
            asText(item['description'])?.trim(),
          ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final done = {for (final id in asJsonList(runtime.value(bind))) asText(id)};
    final count = items.where((item) => done.contains(item.$1)).length;

    void flip(String id) {
      final on = done.contains(id);
      if (on) {
        HapticFeedback.selectionClick();
      } else {
        HapticFeedback.lightImpact();
      }
      runtime.set(bind, [
        for (final item in items)
          if (item.$1 == id ? !on : done.contains(item.$1)) item.$1,
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: count / items.length),
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 420),
                  curve: AssistantMotion.arrive,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 5,
                    color: count == items.length
                        ? colors.success
                        : colors.accent,
                    backgroundColor: colors.fill,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '$count/${items.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: count == items.length ? colors.success : colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final (id, label, description) in items)
          Semantics(
            checked: done.contains(id),
            label: [
              label,
              if (description != null && description.isNotEmpty) description,
            ].join(', '),
            excludeSemantics: true,
            onTap: () => flip(id),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => flip(id),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: _Mark(on: done.contains(id), round: false),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedDefaultTextStyle(
                              duration: reduced
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              // Replaces the theme's style, font and all.
                              style: TextStyle(
                                fontFamily: FontFamily.pretendard,
                                fontSize: 14.5,
                                height: 1.45,
                                fontWeight: FontWeight.w500,
                                color: done.contains(id)
                                    ? colors.muted
                                    : colors.text,
                                decoration: done.contains(id)
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: colors.muted,
                              ),
                              child: Text(label),
                            ),
                            if (description != null && description.isNotEmpty)
                              Text(
                                AppUtils.keepWords(description),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: colors.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
