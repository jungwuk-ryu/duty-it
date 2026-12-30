import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The frame the assistant's cards share.
class AssistantCard extends StatelessWidget {
  const AssistantCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.cardBorder),
        boxShadow: colors.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// A full-width button in a card.
class CardButton extends StatelessWidget {
  const CardButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = CardButtonTone.neutral,
    this.busy = false,
    this.icon,
    this.height = 48,
  });

  final String label;
  final VoidCallback? onPressed;
  final CardButtonTone tone;
  final bool busy;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final (background, foreground) = switch (tone) {
      CardButtonTone.neutral => (colors.fill, colors.text),
      CardButtonTone.accent => (
        colors.accent,
        colors.dark ? const Color(0xFF2A1210) : Colors.white,
      ),
      CardButtonTone.strong => (colors.strong, colors.onStrong),
    };
    final enabled = onPressed != null && !busy;
    final onTap = enabled
        ? () {
            HapticFeedback.lightImpact();
            onPressed!();
          }
        : null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onPressed == null ? .5 : 1,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy) ...[
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: foreground,
                        backgroundColor: foreground.withValues(alpha: .3),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else if (icon != null) ...[
                    Icon(icon, size: 17, color: foreground),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum CardButtonTone { neutral, accent, strong }

/// A question the assistant asks before changing something, such as before
/// removing bookmarks, or before it goes on with its answer, with the
/// buttons that reply to it.
class ConfirmCard extends StatelessWidget {
  const ConfirmCard({
    super.key,
    required this.turn,
    required this.slot,
    required this.part,
    required this.chat,
  });

  final ChatTurn turn;
  final int slot;
  final ConfirmPart part;
  final AssistantChatController chat;

  static const _kept = 'kept';

  void _reply(ConfirmAction action) => unawaited(
    part.holdsAnswer
        ? chat.settle(turn, slot, action)
        : chat.runAction(action.actionId),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final holds = part.holdsAnswer;
    return AssistantCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: holds
                ? _Asked(part.text)
                : Text(
                    part.text,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: colors.text,
                    ),
                  ),
          ),
          Container(height: 1, color: colors.hairline),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Obx(() {
              final states = [
                for (final action in part.actions)
                  chat.actions[action.actionId],
              ];
              final declining = switch (part.cancel) {
                final cancel? => chat.actions[cancel.actionId],
                null => null,
              };
              final done = states.indexWhere(
                (state) => state?.status == ActionStatus.done,
              );
              final running = [
                ...states,
                declining,
              ].any((state) => state?.status == ActionStatus.running);
              final failed = [...states, declining]
                  .whereType<ActionState>()
                  .where((state) => state.status == ActionStatus.failed);
              // The server takes a reply once the answer has come that far.
              final canReply = !running && (!holds || turn.waiting);
              Widget body;
              if (done >= 0) {
                body = _Settled(
                  key: const ValueKey('done'),
                  icon: _DoneMark(),
                  text: states[done]?.message ?? '처리했어요',
                );
              } else if (turn.partState[slot] == _kept) {
                body = _Settled(
                  key: const ValueKey('kept'),
                  icon: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 20,
                    color: colors.icon,
                  ),
                  text: '그대로 둘게요.',
                  muted: true,
                );
              } else {
                body = Column(
                  key: const ValueKey('asking'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (failed.isNotEmpty && !running)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text(
                          failed.last.message ?? '처리하지 못했어요. 다시 눌러 주세요.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: colors.accentInk,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: switch (part.cancel) {
                            final cancel? => CardButton(
                              label: cancel.label,
                              busy: declining?.status == ActionStatus.running,
                              onPressed: canReply ? () => _reply(cancel) : null,
                            ),
                            null => CardButton(
                              label: '취소',
                              onPressed: canReply
                                  ? () {
                                      turn.partState[slot] = _kept;
                                      chat.actions.refresh();
                                    }
                                  : null,
                            ),
                          },
                        ),
                        for (final (index, action) in part.actions.indexed) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: CardButton(
                              label:
                                  states[index]?.status ==
                                          ActionStatus.running &&
                                      !holds
                                  ? '${action.label} 중'
                                  : action.label,
                              tone:
                                  action.style == 'danger' ||
                                      action.style == 'primary'
                                  ? CardButtonTone.accent
                                  : CardButtonTone.neutral,
                              busy:
                                  states[index]?.status == ActionStatus.running,
                              onPressed: canReply ? () => _reply(action) : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              }
              return AnimatedSwitcher(
                duration: AssistantMotion.reduced(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 400),
                switchInCurve: AssistantMotion.arrive,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SizeTransition(
                    sizeFactor: animation,
                    alignment: AlignmentDirectional.topStart,
                    child: child,
                  ),
                ),
                child: body,
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// What the assistant asks before it goes on, over what that means.
class _Asked extends StatelessWidget {
  const _Asked(this.text);

  /// The question, and what there is to know about it from the second line.
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final [question, ...rest] = text.trim().split('\n');
    final note = rest.join('\n').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppUtils.keepWords(question),
          semanticsLabel: question,
          style: TextStyle(
            fontSize: 16,
            height: 1.45,
            fontWeight: FontWeight.w700,
            color: colors.text,
          ),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            style: TextStyle(
              fontSize: 14,
              height: 1.55,
              color: colors.secondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _Settled extends StatelessWidget {
  const _Settled({
    super.key,
    required this.icon,
    required this.text,
    this.muted = false,
  });

  final Widget icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            const SizedBox(width: 4),
            icon,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: muted ? colors.secondary : colors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A green check that pops in.
class _DoneMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: AssistantMotion.reduced(context) ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 500),
      builder: (context, t, child) {
        final scale = t < .55
            ? .6 + .65 * (t / .55)
            : 1.25 - .25 * ((t - .55) / .45);
        return Transform.scale(scale: scale, child: child);
      },
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: colors.success,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.check_rounded,
          size: 14,
          color: colors.dark ? const Color(0xFF10261B) : Colors.white,
        ),
      ),
    );
  }
}

/// Why an answer did not come, and the way on from there.
class TurnErrorCard extends StatelessWidget {
  const TurnErrorCard({
    super.key,
    required this.turn,
    required this.error,
    required this.handlers,
  });

  final ChatTurn turn;
  final TurnError error;
  final TurnHandlers handlers;

  @override
  Widget build(BuildContext context) {
    if (error.isDailyLimit) {
      return DailyLimitCard(turn: turn, handlers: handlers);
    }
    final accepted = turn.turnId != null;
    final (title, button, action) = switch (error.code) {
      TurnError.signedOut => ('로그인이 풀렸어요', '다시 로그인', handlers.signIn),
      TurnError.unsupported => ('지금은 AI 비서를 쓸 수 없어요', null, null),
      TurnError.network => (
        accepted ? '답을 다 받지 못했어요' : '연결이 불안정해요',
        accepted ? '이어 받기' : '다시 시도',
        () => handlers.chat.retry(turn),
      ),
      'ASSISTANT_PAUSED' ||
      'ASSISTANT_UNAVAILABLE' ||
      'ASSISTANT_OVERLOADED' ||
      'ASSISTANT_BUSY' => (
        '앗.. 지금은 요청을 처리할 수 없어요',
        '다시 시도',
        () => handlers.chat.retry(turn),
      ),
      'ASSISTANT_TURN_UNAVAILABLE' || 'NOT_FOUND' => (
        '답을 이어 받지 못했어요',
        '다시 물어보기',
        () => handlers.ask(turn.userText),
      ),
      _ => ('앗.. 답을 만들지 못했어요', '다시 시도', () => handlers.chat.retry(turn)),
    };
    return SnoozeCard(
      title: title,
      message: error.message,
      notCounted: error.notCounted,
      retryAfterSeconds: error.retryAfterSeconds,
      button: error.canRetry || error.code == TurnError.signedOut
          ? button
          : null,
      onPressed: action,
    );
  }
}

/// The assistant resting: a request it could not take, and a way to ask
/// again.
class SnoozeCard extends StatefulWidget {
  const SnoozeCard({
    super.key,
    required this.title,
    required this.message,
    this.notCounted = false,
    this.retryAfterSeconds,
    this.button,
    this.onPressed,
  });

  final String title;
  final String message;
  final bool notCounted;
  final int? retryAfterSeconds;
  final String? button;
  final VoidCallback? onPressed;

  /// What the card says under its title. The server's words are written to
  /// stand alone: their "앗.." is left to the title, and so is a first
  /// sentence that says what the title says.
  static String bodyOf(String title, String message) {
    final opener = RegExp(r'^앗[.…]*\s*');
    final heading = title.replaceFirst(opener, '');
    final body = message.trim().replaceFirst(opener, '');
    if (heading.isEmpty || !body.startsWith(heading)) return body;
    final rest = body.substring(heading.length);
    if (rest.isEmpty) return '';
    final stop = RegExp(r'^[.!?…]+\s*').firstMatch(rest);
    return stop == null ? body : rest.substring(stop.end);
  }

  @override
  State<SnoozeCard> createState() => _SnoozeCardState();
}

class _SnoozeCardState extends State<SnoozeCard> {
  Timer? _timer;
  late DateTime _until;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(SnoozeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.retryAfterSeconds != widget.retryAfterSeconds) _start();
  }

  void _start() {
    _timer?.cancel();
    final wait = widget.retryAfterSeconds;
    _until = DateTime.now().add(Duration(seconds: wait ?? 0));
    if (wait == null || wait <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {});
      if (DateTime.now().isAfter(_until)) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final left = _until.difference(DateTime.now()).inSeconds;
    final button = widget.button;
    final body = SnoozeCard.bodyOf(widget.title, widget.message);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
      decoration: BoxDecoration(
        color: colors.subtleFill,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const SnoozingOrb(),
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(
              AppUtils.keepWords(widget.title),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                height: 1.45,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              AppUtils.keepWords(body),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: colors.secondary,
              ),
            ),
          ],
          if (widget.notCounted) ...[
            const SizedBox(height: 12),
            const NotCountedBadge(),
          ],
          if (button != null) ...[
            const SizedBox(height: 14),
            CardButton(
              label: left > 0 ? '$button · $left초 뒤 권장' : button,
              icon: Icons.refresh_rounded,
              tone: CardButtonTone.strong,
              onPressed: widget.onPressed,
            ),
          ],
        ],
      ),
    );
  }
}

/// A sleepy orb, breathing slowly as z's drift up from it.
class SnoozingOrb extends StatefulWidget {
  const SnoozingOrb({super.key});

  @override
  State<SnoozingOrb> createState() => _SnoozingOrbState();
}

class _SnoozingOrbState extends State<SnoozingOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AssistantMotion.reduced(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    const zs = [
      (48.0, 4.0, 13.0, 0.0),
      (56.0, -4.0, 11.0, 1.1),
      (44.0, -8.0, 10.0, 2.2),
    ];
    return ExcludeSemantics(
      child: SizedBox(
        width: 64,
        height: 64,
        child: AnimatedBuilder(
          animation: _clock,
          builder: (context, _) {
            final t = _clock.value;
            final breath = (1 - math.cos(2 * math.pi * t)) / 2;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Transform.translate(
                      offset: Offset(0, 2 * breath),
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.diagonal3Values(
                          1 + .04 * breath,
                          1 - .03 * breath,
                          1,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-.28, -.4),
                              radius: .95,
                              colors: colors.dark
                                  ? const [
                                      Color(0xFF6B5B59),
                                      Color(0xFF574745),
                                      Color(0xFF473836),
                                      Color(0xFF3B2D2B),
                                    ]
                                  : const [
                                      Color(0xFFFFFFFF),
                                      Color(0xFFF6ECEB),
                                      Color(0xFFEBD6D3),
                                      Color(0xFFDDBDB9),
                                    ],
                              stops: const [0, .4, .75, 1],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x2E784C4C),
                                blurRadius: 20,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                for (final (left, top, size, delay) in zs)
                  _drift(t * 3.3, delay, left, top, size, colors.disabled),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _drift(
    double seconds,
    double delay,
    double left,
    double top,
    double size,
    Color color,
  ) {
    final p = ((seconds - delay) % 3.3) / 3.3;
    double opacity;
    if (p < .25) {
      opacity = p / .25;
    } else if (p < .8) {
      opacity = 1 - (p - .25) / .55;
    } else {
      opacity = 0;
    }
    final travel = (p / .8).clamp(0.0, 1.0);
    return Positioned(
      left: left + 9 * travel,
      top: top + 4 - 22 * travel,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: .7 + .45 * travel,
          child: Text(
            'z',
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Today's questions are used up: when they come back, how to have more of
/// them, and what still works meanwhile.
class DailyLimitCard extends StatefulWidget {
  const DailyLimitCard({super.key, required this.turn, required this.handlers});

  /// The question the day had no room for.
  final ChatTurn turn;
  final TurnHandlers handlers;

  /// When the day's questions come back, as "자정에" or "9시 30분에".
  static String refillAt(DateTime? resetsAt) {
    final reset = resetsAt?.toLocal();
    if (reset == null || (reset.hour == 0 && reset.minute == 0)) return '자정에';
    return '${reset.hour}시 ${reset.minute.toString().padLeft(2, '0')}분에';
  }

  @override
  State<DailyLimitCard> createState() => _DailyLimitCardState();
}

class _DailyLimitCardState extends State<DailyLimitCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AssistantMotion.reduced(context)) {
      _flip.stop();
    } else if (!_flip.isAnimating) {
      _flip.repeat();
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _askAgain() => widget.handlers.chat.retry(widget.turn);

  Future<void> _seePlus() async {
    final isThere = await PlusSheet.show(context, goesOn: true);
    if (!isThere || !mounted) return;
    final questions = PlusService.current?.mine.value?.plan.dailyQuestions;
    widget.handlers.toast(
      '듀잇 플러스를 시작했어요${questions == null ? '' : '. 하루 $questions번 물어봐요'}',
      done: true,
    );
    _askAgain();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Obx(() {
      final quota = AssistantService.current?.status.value?.quota;
      final limit = quota?.limit ?? 30;
      // What is left counts: long answers can use up a day before its number.
      final used = limit - (quota?.remaining ?? 0).clamp(0, limit);
      // Another day has begun, or there is more to a day now.
      final hasRoom = quota != null && !quota.exhausted;
      final plus = PlusNow.current;
      final offered = plus != null && plus.isOffered
          ? plus.plan.dailyQuestions
          : 0;
      final when = hasRoom
          ? '오늘 ${quota.remaining}번 남았어요'
          : '${DailyLimitCard.refillAt(quota?.resetsAt)} 다시 채워져요';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors.dark
                ? const [Color(0xFF1F1F22), Color(0xFF2A2220)]
                : const [Color(0xFFFFFFFF), Color(0xFFFBF6F5)],
          ),
          border: Border.all(
            color: colors.dark ? colors.cardBorder : const Color(0xFFF0E6E4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.accentSurface,
                    shape: BoxShape.circle,
                  ),
                  child: AnimatedBuilder(
                    animation: _flip,
                    builder: (context, child) {
                      final p = ((_flip.value - .72) / .28).clamp(0.0, 1.0);
                      final turn = Curves.easeInOutCubic.transform(p);
                      return Transform.rotate(
                        angle: hasRoom ? 0 : math.pi * turn,
                        child: child,
                      );
                    },
                    child: Icon(
                      hasRoom
                          ? Icons.chat_bubble_outline_rounded
                          : Icons.hourglass_empty_rounded,
                      size: 22,
                      color: colors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasRoom ? '다시 물어볼 수 있어요' : '오늘 질문을 모두 썼어요',
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.45,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      Text(
                        '$used / $limit · $when',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.icon,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _QuotaTicks(limit: limit, used: used),
            const SizedBox(height: 12),
            if (!hasRoom) ...[
              Text(
                AppUtils.keepWords(
                  '북마크와 캘린더는 지금도 그대로 쓸 수 있어요.'
                  '${offered > limit ? ' 듀잇 플러스면 하루 $offered번까지 물어볼 수 있어요.' : ''}',
                ),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: colors.secondary,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (hasRoom)
              CardButton(label: '다시 물어보기', onPressed: _askAgain)
            else if (offered > limit) ...[
              CardButton(
                label: '듀잇 플러스 보기 · ${plus!.perMonth}',
                tone: CardButtonTone.accent,
                onPressed: () => unawaited(_seePlus()),
              ),
              const SizedBox(height: 8),
              CardButton(
                label: '내일 물어볼게요',
                onPressed: () => widget.handlers.chat.takeBack(widget.turn),
              ),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PillButton(
                    label: '북마크 보기',
                    dense: true,
                    onPressed: () => widget.handlers.openTab(2),
                  ),
                  PillButton(
                    label: '캘린더 보기',
                    dense: true,
                    onPressed: () => widget.handlers.openTab(3),
                  ),
                ],
              ),
          ],
        ),
      );
    });
  }
}

/// Today's questions, one mark each, filling in one after another.
class _QuotaTicks extends StatelessWidget {
  const _QuotaTicks({required this.limit, required this.used});

  final int limit;
  final int used;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    if (limit > 40) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: limit == 0 ? 1 : used / limit,
          minHeight: 6,
          color: colors.accent,
          backgroundColor: colors.fill,
        ),
      );
    }
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < limit; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : 0, end: 1),
                duration: Duration(milliseconds: 400 + i * 25),
                curve: Interval(math.min(.9, i * 25 / (400 + i * 25)), 1),
                builder: (context, t, _) => Container(
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    color: (i < used ? colors.accent : colors.fill).withValues(
                      alpha: t,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
