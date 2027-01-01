import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_ribbon_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/sky_button.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Whatever fills the roster when no duty is ahead. The folded card has room
/// for the short label alone.
typedef FillAction = ({
  IconData icon,
  String label,
  String shortLabel,
  VoidCallback onTap,
});

/// How long until the next duty, under the sky of the hour. Folded it takes
/// one line, so that the month below fits the screen; it only folds and
/// unfolds when asked.
class NextDutyCard extends StatefulWidget {
  const NextDutyCard({
    super.key,
    required this.now,
    required this.state,
    required this.ribbon,
    required this.folded,
    required this.onHint,
    this.onFold,
    this.fill,
  });

  final DateTime now;
  final DutyNow state;
  final DutyRibbon ribbon;
  final bool folded;

  /// Null where there is room for all of it at all times.
  final ValueChanged<bool>? onFold;

  /// A hint that can be acted on was tapped.
  final ValueChanged<DutyHint> onHint;
  final FillAction? fill;

  /// How round its corners are, [fold] of the way to the one line.
  static double radiusAt(double fold) => 32 - 5 * fold;

  @override
  State<NextDutyCard> createState() => _NextDutyCardState();
}

class _NextDutyCardState extends State<NextDutyCard>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 340);
  static const _curve = Cubic(.32, .72, 0, 1);

  late final _fold = AnimationController(
    vsync: this,
    duration: _duration,
    value: widget.folded ? 1 : 0,
  );

  /// How high the one line of the folded card is.
  final _line = ValueNotifier<double?>(null);

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(NextDutyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.folded == widget.folded) return;
    final target = widget.folded ? 1.0 : 0.0;
    if (_reduced) {
      _fold.value = target;
    } else {
      _fold.animateTo(target, curve: _curve);
    }
  }

  @override
  void dispose() {
    _fold.dispose();
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sky = DutySky.at(widget.now);
    final motion = _reduced ? Duration.zero : _duration;
    return AnimatedBuilder(
      animation: Listenable.merge([_fold, _line]),
      builder: (context, child) {
        final radius = BorderRadius.circular(
          NextDutyCard.radiusAt(_fold.value),
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D0E163C),
                blurRadius: 30,
                spreadRadius: -16,
                offset: Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: CustomPaint(
              painter: DutySkyPainter(
                sky: sky,
                fold: _fold.value,
                line: _line.value,
              ),
              child: child,
            ),
          ),
        );
      },
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: sky.ink,
            fontFamily: FontFamily.pretendard,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: sky.ink),
            child: AppAnimatedSize(
              duration: _duration,
              curve: _curve,
              child: AnimatedSwitcher(
                duration: motion,
                switchInCurve: const Interval(.25, 1, curve: Curves.easeOut),
                switchOutCurve: const Interval(.6, 1, curve: Curves.easeIn),
                // What leaves gives up its place at once, so that the card
                // takes the height of what comes.
                layoutBuilder: (current, previous) => Stack(
                  children: [
                    for (final child in previous)
                      Positioned(top: 0, left: 0, right: 0, child: child),
                    ?current,
                  ],
                ),
                child: MediaQuery.withClampedTextScaling(
                  key: ValueKey(widget.folded),
                  maxScaleFactor: 1.6,
                  child: widget.folded
                      ? _FoldedCard(
                          card: widget,
                          sky: sky,
                          onLine: (height) => _line.value = height,
                        )
                      : _OpenCard(card: widget, sky: sky),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _timeLeft(NextDutyCard card) =>
    '${card.state.countdownLabel} '
    '${DutyWords.countdown(card.state.minutesLeft(card.now)!).map((part) => '${part.$1}${part.$2}').join(' ')}';

/// The numbers of the countdown larger than their units.
class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.minutes,
    required this.number,
    required this.unit,
    required this.gap,
  });

  final int minutes;
  final double number;
  final double unit;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final parts = DutyWords.countdown(minutes);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (final (index, (value, name)) in parts.indexed) ...[
          Text(
            '$value',
            style: TextStyle(
              fontSize: number,
              fontWeight: FontWeight.w800,
              letterSpacing: -number * .045,
              height: 1.05,
            ),
          ),
          SizedBox(width: unit * .16),
          Text(
            name,
            style: TextStyle(
              fontSize: unit,
              fontWeight: FontWeight.w700,
              height: 1.05,
            ),
          ),
          if (index < parts.length - 1) SizedBox(width: gap),
        ],
      ],
    );
  }
}

/// The amber mark of too short a rest.
class _RestMark extends StatelessWidget {
  const _RestMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: const BoxDecoration(
      color: DutySky.warn,
      shape: BoxShape.circle,
    ),
    child: const Icon(Icons.bolt_rounded, size: 14, color: DutySky.onWarn),
  );
}

class _FoldedCard extends StatelessWidget {
  const _FoldedCard({
    required this.card,
    required this.sky,
    required this.onLine,
  });

  final NextDutyCard card;
  final DutySky sky;
  final ValueChanged<double> onLine;

  @override
  Widget build(BuildContext context) {
    final state = card.state;
    final minutes = state.minutesLeft(card.now);
    final leaving = state.hints
        .where((line) => line.hint == DutyHint.logLeaving && !line.done)
        .firstOrNull;
    final showsTime = minutes != null && leaving == null;
    // With large text what stands aside goes under the words.
    final stacks = stacksForText(context);
    final button = leaving != null
        ? SkyButton(
            sky: sky,
            icon: Icons.check_rounded,
            label: '퇴근 기록',
            semanticLabel: leaving.text,
            onTap: () => card.onHint(DutyHint.logLeaving),
          )
        : minutes == null && card.fill != null
        ? SkyButton(
            sky: sky,
            icon: card.fill!.icon,
            label: card.fill!.shortLabel,
            semanticLabel: card.fill!.label,
            onTap: card.fill!.onTap,
          )
        : null;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                state.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  height: 1.3,
                ),
              ),
            ),
            if (state.gap != null) ...[
              const SizedBox(width: 6),
              const _RestMark(),
            ],
          ],
        ),
        const SizedBox(height: 1),
        Text(
          state.shortDetail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: sky.ink.withValues(alpha: .86),
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        if (stacks && showsTime)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 8,
                children: [
                  _countdownName(state),
                  _Countdown(minutes: minutes, number: 21, unit: 13.5, gap: 5),
                ],
              ),
            ),
          )
        else if (stacks && button != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: _room(button)),
      ],
    );
    final line = Stack(
      alignment: Alignment.centerRight,
      children: [
        Semantics(
          button: card.onFold != null,
          onTapHint: '카드 펼치기',
          label: [
            state.title,
            if (state.gap != null) state.eyebrow,
            state.shortDetail,
            if (minutes != null) _timeLeft(card),
          ].join(', '),
          excludeSemantics: true,
          onTap: card.onFold == null ? null : () => card.onFold!(false),
          child: InkWell(
            onTap: card.onFold == null ? null : () => card.onFold!(false),
            splashFactory: NoSplash.splashFactory,
            highlightColor: sky.ink.withValues(alpha: .06),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(_left, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: 10),
                    if (!stacks && showsTime)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _countdownName(state),
                          const SizedBox(height: 1),
                          _Countdown(
                            minutes: minutes,
                            number: 21,
                            unit: 13.5,
                            gap: 5,
                          ),
                        ],
                      )
                    else if (!stacks && button != null)
                      _room(button),
                    const SizedBox(width: 6),
                    if (card.onFold != null)
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: sky.ink.withValues(alpha: .72),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (button != null)
          if (stacks)
            Positioned(left: _left, bottom: 12, child: button)
          else
            Padding(
              padding: EdgeInsets.only(right: card.onFold == null ? 18 : 40),
              child: button,
            ),
      ],
    );
    final trouble = state.trouble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizeReporter(onHeight: onLine, child: line),
        if (trouble != null)
          _TroubleStrip(
            trouble.line,
            onTap: () => card.onHint(DutyHint.alarmTrouble),
          ),
      ],
    );
  }

  /// Beside the moon or the sun.
  static const _left = 65.0;

  Widget _countdownName(DutyNow state) => Text(
    state.countdownLabel == '다음 근무까지' ? '근무까지' : state.countdownLabel!,
    style: TextStyle(
      color: sky.ink.withValues(alpha: .86),
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      height: 1.35,
    ),
  );

  /// The place of a button that lies on top of the card: it is no part of what
  /// unfolds it.
  static Widget _room(Widget button) =>
      Visibility.maintain(visible: false, child: button);
}

/// Stands under the folded card, which shows no hints: whoever counts on an
/// alarm has to see that it does not ring.
class _TroubleStrip extends StatelessWidget {
  const _TroubleStrip(this.text, {required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const words = TextStyle(
      color: DutySky.onWarn,
      fontSize: 14,
      fontWeight: FontWeight.w700,
      letterSpacing: -.3,
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: Material(
            color: DutySky.warn,
            borderRadius: BorderRadius.circular(19),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 6, 6, 6),
                child: Row(
                  spacing: 8,
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      size: 19,
                      color: DutySky.onWarn,
                    ),
                    Expanded(
                      child: Text(
                        AppUtils.keepWords(text),
                        semanticsLabel: text,
                        style: words,
                      ),
                    ),
                    Container(
                      constraints: const BoxConstraints(minHeight: 34),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: DutySky.onWarn,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '고치기',
                        style: words.copyWith(
                          color: Colors.white,
                          fontSize: 13.5,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  const _OpenCard({required this.card, required this.sky});

  final NextDutyCard card;
  final DutySky sky;

  @override
  Widget build(BuildContext context) {
    final state = card.state;
    final minutes = state.minutesLeft(card.now);
    final quiet = sky.ink.withValues(alpha: .86);
    // Right after a duty there is more to do than at any other time.
    final asks =
        state.moment == DutyMoment.sleeping || state.endedJustNow != null;
    final hints = state.hints
        .take((asks ? 4 : 3) + (state.trouble == null ? 0 : 1))
        .toList();
    final words = Padding(
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 28),
            alignment: Alignment.centerLeft,
            // Clear of the button that folds the card.
            padding: EdgeInsets.only(right: card.onFold == null ? 0 : 36),
            child: state.gap == null
                ? Text(
                    state.eyebrow,
                    style: TextStyle(
                      color: quiet,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  )
                : _RestPill(state.eyebrow),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 9,
              children: [
                Text(
                  state.title,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.9,
                    height: 1.25,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    state.detail,
                    style: TextStyle(
                      color: quiet,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (minutes != null)
            Semantics(
              label: _timeLeft(card),
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      state.countdownLabel!,
                      style: TextStyle(
                        color: quiet,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    _Countdown(minutes: minutes, number: 44, unit: 19, gap: 8),
                  ],
                ),
              ),
            )
          else if (card.fill case final fill?)
            Align(
              alignment: Alignment.centerLeft,
              child: SkyButton(
                sky: sky,
                icon: fill.icon,
                label: fill.label,
                onTap: fill.onTap,
              ),
            ),
          const SizedBox(height: 10),
          DutyRibbonStrip(ribbon: card.ribbon, now: card.now, sky: sky),
        ],
      ),
    );
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              words,
              if (hints.isNotEmpty) ...[
                const SizedBox(height: 8),
                _hints(hints),
              ],
            ],
          ),
        ),
        if (card.onFold != null)
          Positioned(
            top: 4,
            right: 8,
            child: _FoldButton(sky: sky, onTap: () => card.onFold!(true)),
          ),
      ],
    );
  }

  static const _inset = 18.0;

  /// One line that scrolls under the edges of the card, fading at its end
  /// while there is more.
  Widget _hints(List<DutyHintLine> hints) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => LinearGradient(
      colors: const [Colors.black, Colors.black, Colors.transparent],
      stops: [0, 1 - 30 / math.max(bounds.width, 60), 1],
    ).createShader(bounds),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: _inset, right: 30),
      child: Row(
        spacing: 6,
        children: [
          for (final hint in hints)
            _HintChip(
              hint: hint,
              sky: sky,
              hasAlarms: card.state.hasAlarms,
              onTap: () => card.onHint(hint.hint),
            ),
        ],
      ),
    ),
  );
}

class _RestPill extends StatelessWidget {
  const _RestPill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(5, 3, 9, 3),
    decoration: BoxDecoration(
      color: DutySky.warn,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.bolt_rounded, size: 14, color: DutySky.onWarn),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(
              color: DutySky.onWarn,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
      ],
    ),
  );
}

class _FoldButton extends StatelessWidget {
  const _FoldButton({required this.sky, required this.onTap});

  final DutySky sky;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '카드 접기',
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: sky.inverse.withValues(alpha: .34),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
          ),
        ),
      ),
    ),
  );
}

/// A thing to know, or to write down with one tap.
class _HintChip extends StatelessWidget {
  const _HintChip({
    required this.hint,
    required this.sky,
    required this.hasAlarms,
    required this.onTap,
  });

  final DutyHintLine hint;
  final DutySky sky;

  /// Whether there is more to a time to get up than to know it.
  final bool hasAlarms;
  final VoidCallback onTap;

  static IconData _icon(DutyHint hint) => switch (hint) {
    DutyHint.drowsyHours => Icons.bedtime_rounded,
    DutyHint.caffeine => Icons.local_cafe_rounded,
    DutyHint.handover => Icons.schedule_rounded,
    DutyHint.leaveTime || DutyHint.setCommute => Icons.directions_walk_rounded,
    DutyHint.wakeTime => Icons.wb_sunny_rounded,
    DutyHint.nap || DutyHint.bedtime => Icons.bed_rounded,
    DutyHint.holidayPay => Icons.star_rounded,
    DutyHint.logLeaving => Icons.check_rounded,
    DutyHint.logMeal => Icons.restaurant_rounded,
    DutyHint.diary => Icons.edit_outlined,
    DutyHint.alarm => Icons.alarm_rounded,
    DutyHint.alarmOff || DutyHint.noAlarm => Icons.alarm_off_rounded,
    DutyHint.setAlarm => Icons.alarm_add_rounded,
    DutyHint.alarmTrouble => Icons.bolt_rounded,
  };

  /// Whether it opens something, rather than being on or off.
  bool get _opens => switch (hint.hint) {
    DutyHint.setCommute ||
    DutyHint.diary ||
    DutyHint.alarm ||
    DutyHint.alarmOff ||
    DutyHint.setAlarm ||
    DutyHint.noAlarm ||
    DutyHint.alarmTrouble => true,
    DutyHint.wakeTime || DutyHint.nap => hasAlarms,
    _ => false,
  };

  bool get _acts => switch (hint.hint) {
    DutyHint.logLeaving || DutyHint.logMeal => true,
    _ => _opens,
  };

  /// Asked for right after a shift, and the first thing to do then.
  bool get _asks => hint.hint == DutyHint.logLeaving && !hint.done;

  @override
  Widget build(BuildContext context) {
    final warns = hint.hint == DutyHint.alarmTrouble;
    final ink = warns
        ? DutySky.onWarn
        : _asks
        ? sky.inverse
        : sky.ink;
    final past = hint.done && !_acts;
    final chip = Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.fromLTRB(10, 6, 13, 6),
      decoration: BoxDecoration(
        color: warns
            ? DutySky.warn
            : _asks
            ? sky.ink
            : sky.chip,
        borderRadius: BorderRadius.circular(17),
        // Something that could be there and is not yet.
        border: hint.hint == DutyHint.setAlarm
            ? Border.all(color: sky.ink.withValues(alpha: .55))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(
            _icon(hint.hint),
            size: 16,
            color: hint.done && _acts && !_opens ? sky.done : ink,
          ),
          Text(
            hint.text,
            style: TextStyle(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
    if (!_acts) return Opacity(opacity: past ? .7 : 1, child: chip);
    return Semantics(
      button: true,
      toggled: _opens ? null : hint.done,
      enabled: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        // Fingers get more than the chip shows.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: chip,
        ),
      ),
    );
  }
}
