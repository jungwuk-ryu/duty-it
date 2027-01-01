import 'dart:async';

import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:duty_it/app/modules/assistant/widgets/thinking_row.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Draws a widget the assistant made, in its turn.
typedef WidgetPartBuilder = Widget Function(
  BuildContext context,
  ChatTurn turn,
  int slot,
  WidgetPart part,
);

/// Shows a short note at the bottom of the chat, with a button when
/// [action] is given. [done] marks a note that confirms what the user did;
/// any other, a problem or a limit, shows as information.
typedef ShowToast = void Function(
  String message, {
  String? action,
  VoidCallback? onAction,
  bool done,
});

/// What a turn on the screen can do beyond itself.
class TurnHandlers {
  const TurnHandlers({
    required this.chat,
    required this.ask,
    required this.toast,
    required this.openMemory,
    required this.signIn,
    required this.openTab,
    required this.buildWidget,
    required this.openLink,
    this.openDay = _stayHere,
    this.bringInDuties = _askNothing,
    this.keepInView = _leaveAsIs,
  });

  final AssistantChatController chat;

  /// Asks a new question, as if typed.
  final void Function(String text) ask;
  final ShowToast toast;
  final VoidCallback openMemory;
  final VoidCallback signIn;

  /// Opens one of the app's main tabs: 2 for bookmarks, 3 for the calendar.
  final void Function(int tab) openTab;
  final WidgetPartBuilder buildWidget;
  final void Function(String href) openLink;

  /// Opens the calendar at a day.
  final void Function(DateTime day) openDay;

  /// Has the user bring in their roster, and asks [question] once it is
  /// there.
  final void Function(String question) bringInDuties;

  /// Brings [target] into sight between the header and the field, as when a
  /// tap opened it below them.
  final void Function(BuildContext target) keepInView;

  static void _stayHere(DateTime day) {}
  static void _askNothing(String question) {}
  static void _leaveAsIs(BuildContext target) {}
}

/// A question and its answer.
class TurnView extends StatelessWidget {
  const TurnView({
    super.key,
    required this.turn,
    required this.handlers,
    this.minHeight = 0,
    this.onRevealed,
  });

  final ChatTurn turn;
  final TurnHandlers handlers;

  /// Room kept below the question while its answer grows into it.
  final double minHeight;
  final VoidCallback? onRevealed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: ListenableBuilder(
        listenable: turn,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            UserBubble(turn: turn),
            const SizedBox(height: 18),
            _Answer(turn: turn, handlers: handlers, onRevealed: onRevealed),
          ],
        ),
      ),
    );
  }
}

/// Whether [turn]'s [key] arrives now: the first time it shows while the
/// chat is open, and only for a turn asked or followed here.
bool _arrives(ChatTurn turn, Object key) => turn.live && turn.shown.add(key);

/// The question, on the right.
class UserBubble extends StatelessWidget {
  const UserBubble({super.key, required this.turn});

  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 11),
      decoration: BoxDecoration(
        color: colors.bubble,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(6),
        ),
      ),
      child: Text(
        AppUtils.keepWords(turn.userText),
        style: TextStyle(fontSize: 15, height: 1.55, color: colors.text),
      ),
    );
    final question = Align(
      alignment: Alignment.centerRight,
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * .8),
          child: Semantics(
            label: '내 질문',
            child: GestureDetector(
              onLongPress: () {
                HapticFeedback.selectionClick();
                Clipboard.setData(ClipboardData(text: turn.userText));
                _TurnToast.of(context)?.call('질문을 복사했어요');
              },
              child: Arrive(
                play: _arrives(turn, 'question'),
                rise: 10,
                scale: .94,
                alignment: Alignment.bottomRight,
                duration: const Duration(milliseconds: 550),
                child: bubble,
              ),
            ),
          ),
        ),
      ),
    );
    if (!PatientWords.isCovered(turn.userText)) return question;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        question,
        Padding(
          padding: const EdgeInsets.only(top: 5, right: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 13, color: colors.muted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '환자 정보는 가리고 보냈어요',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: colors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Lets a bubble deep in the list show a toast.
class TurnToastScope extends InheritedWidget {
  const TurnToastScope({super.key, required this.toast, required super.child});

  final ShowToast toast;

  @override
  bool updateShouldNotify(TurnToastScope oldWidget) => false;
}

abstract final class _TurnToast {
  static ShowToast? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TurnToastScope>()?.toast;
}

class _Answer extends StatelessWidget {
  const _Answer({required this.turn, required this.handlers, this.onRevealed});

  final ChatTurn turn;
  final TurnHandlers handlers;
  final VoidCallback? onRevealed;

  @override
  Widget build(BuildContext context) {
    final activity = turn.activity;
    final visible = turn.hasVisibleOutput;
    final growing = turn.growingSlot;
    // The text names items by ref: by what the widgets call them.
    final names = EntityNames(turn.entities, elsewhere: handlers.chat.entity);
    final children = <Widget>[];
    void add(Widget child) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 14));
      children.add(child);
    }

    // Busy before anything shows: its face leads the answer.
    children.add(
      _Swap(
        child: activity != null && !visible
            ? ThinkingRow(key: const ValueKey('thinking'), text: activity)
            : null,
      ),
    );

    for (final MapEntry(key: slot, value: part) in turn.parts) {
      switch (part) {
        case TextPart(:final text):
          if (text.trim().isEmpty && slot != growing) continue;
          final kept = turn.partState[slot];
          final memo = kept is RevealMemo
              ? kept
              : (turn.partState[slot] = RevealMemo());
          add(
            FlowingText(
              key: ValueKey('text-$slot'),
              text: text,
              memo: memo,
              animate: turn.live,
              writing: turn.running && slot == growing,
              caret: turn.running && slot == growing && activity == null,
              onLink: handlers.openLink,
              refs: names,
              onRevealed: onRevealed,
            ),
          );
        case WidgetPart():
          add(
            Arrive(
              key: ValueKey('widget-$slot'),
              play: _arrives(turn, 'part-$slot'),
              rise: 22,
              scale: .97,
              grow: true,
              child: handlers.buildWidget(context, turn, slot, part),
            ),
          );
        case ConfirmPart():
          add(
            Arrive(
              key: ValueKey('confirm-$slot'),
              play: _arrives(turn, 'part-$slot'),
              rise: 22,
              scale: .97,
              grow: true,
              child: ConfirmCard(
                turn: turn,
                slot: slot,
                part: part,
                chat: handlers.chat,
              ),
            ),
          );
        case NoticePart():
          add(
            Arrive(
              key: ValueKey('notice-$slot'),
              play: _arrives(turn, 'part-$slot'),
              grow: true,
              child: NoticeView(
                notice: part,
                alone: !visible,
                onAsk: handlers.ask,
                question: turn.userText,
              ),
            ),
          );
        case SuggestionsPart():
          // Below the answer's own buttons, once it has ended.
          continue;
      }
    }

    // Busy again after something showed, as while a tool runs.
    if (visible) {
      children.add(
        _Swap(
          child: activity != null
              ? Padding(
                  key: const ValueKey('thinking-after'),
                  padding: const EdgeInsets.only(top: 14),
                  child: ThinkingRow(text: activity),
                )
              : null,
        ),
      );
    }

    if (turn.stopped) {
      add(
        Arrive(
          key: const ValueKey('stopped'),
          play: _arrives(turn, 'stopped'),
          rise: 8,
          child: StoppedNote(answered: visible, notCounted: turn.notCounted),
        ),
      );
    }

    children.add(
      _Swap(
        child: turn.phase == TurnPhase.failed && turn.error != null
            ? Padding(
                key: ValueKey('error-${turn.error!.code}'),
                padding: EdgeInsets.only(top: children.length > 1 ? 14 : 0),
                child: TurnErrorCard(
                  turn: turn,
                  error: turn.error!,
                  handlers: handlers,
                ),
              )
            : null,
      ),
    );

    if (turn.phase == TurnPhase.finished && visible && !turn.waiting) {
      children.add(
        Arrive(
          key: const ValueKey('done'),
          play: _arrives(turn, 'done'),
          rise: 0,
          duration: const Duration(milliseconds: 500),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: AnswerActions(turn: turn, handlers: handlers),
          ),
        ),
      );
      if (turn.touchedMemory) {
        children.add(
          Arrive(
            key: const ValueKey('memory'),
            play: _arrives(turn, 'memory'),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: MemoryChip(onTap: handlers.openMemory),
              ),
            ),
          ),
        );
      }
      if (turn.suggestions.isNotEmpty) {
        children.add(
          Arrive(
            key: const ValueKey('next'),
            play: _arrives(turn, 'next'),
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: NextQuestions(turn.suggestions, onAsk: handlers.ask),
            ),
          ),
        );
      }
    }

    return Semantics(
      container: true,
      label: '듀잇 AI의 답',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// What to ask next about an answer, each a tap away.
class NextQuestions extends StatelessWidget {
  const NextQuestions(this.items, {super.key, required this.onAsk});

  final List<AssistantSuggestion> items;
  final void Function(String text) onAsk;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '이어서 물어보기',
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final AssistantSuggestion(:label, :text) in items)
          PillButton(label: label, onPressed: () => onAsk(text)),
      ],
    ),
  );
}

/// Shows [child] when there is one, opening and closing its room smoothly.
class _Swap extends StatelessWidget {
  const _Swap({this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final reduced = AssistantMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 380),
      switchInCurve: AssistantMotion.arrive,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => GrowTransition(
        sizeFactor: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      child:
          child ??
          const SizedBox(key: ValueKey('none'), width: double.infinity),
    );
  }
}

/// A note the server added to an answer, such as that it was cut short.
class NoticeView extends StatelessWidget {
  const NoticeView({
    super.key,
    required this.notice,
    required this.onAsk,
    required this.question,
    this.alone = false,
  });

  final NoticePart notice;

  /// Nothing else in the answer shows.
  final bool alone;
  final void Function(String text) onAsk;

  /// The question the answer is for, to send again.
  final String question;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final (label, text) = switch (notice.code) {
      'ASSISTANT_TRUNCATED' => ('이어서 듣기', '계속'),
      'ASSISTANT_INTERRUPTED' ||
      'ASSISTANT_TIMEOUT' ||
      'ASSISTANT_EMPTY' ||
      'ASSISTANT_FAILED' => ('다시 물어보기', question),
      'ASSISTANT_CONTEXT_TOO_LONG' => (null, null),
      _ => (null, null),
    };
    final (surface, ink, icon) = switch (notice.level) {
      'error' => (
        colors.subtleFill,
        colors.secondary,
        Icons.error_outline_rounded,
      ),
      'warning' => (
        colors.warningSurface,
        colors.warningInk,
        Icons.info_outline_rounded,
      ),
      _ => (colors.subtleFill, colors.secondary, Icons.info_outline_rounded),
    };
    final message = Text(
      notice.text.isEmpty ? '답을 끝까지 만들지 못했어요.' : notice.text,
      style: TextStyle(fontSize: 13, height: 1.5, color: ink),
    );
    final button = label != null && text != null && text.isNotEmpty
        ? PillButton(label: label, onPressed: () => onAsk(text), dense: true)
        : null;
    // Large text leaves no room for the message beside its button.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: button != null && stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [message, const SizedBox(height: 8), button],
                  )
                : message,
          ),
          if (button != null && !stacked) ...[const SizedBox(width: 6), button],
        ],
      ),
    );
  }
}

/// That an answer was stopped, and what happens to it.
class StoppedNote extends StatelessWidget {
  const StoppedNote({
    super.key,
    required this.answered,
    this.notCounted = false,
  });

  /// Some of the answer showed before it stopped.
  final bool answered;
  final bool notCounted;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.subtleFill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colors.icon,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    answered
                        ? '멈췄어요. 여기까지 쓴 답은 남겨 두고, 다음 질문에서 이어 갈게요.'
                        : '멈췄어요. 다시 물어보면 이어서 찾을게요.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: colors.secondary,
                    ),
                  ),
                ),
              ],
            ),
            if (notCounted) ...[
              const SizedBox(height: 8),
              const NotCountedBadge(),
            ],
          ],
        ),
      ),
    );
  }
}

/// That a question did not use up one of today's.
class NotCountedBadge extends StatelessWidget {
  const NotCountedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: colors.successSurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 14, color: colors.success),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '이번 질문은 횟수에서 빠지지 않았어요',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.success,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Copy, rate, and say why an answer fell short.
class AnswerActions extends StatefulWidget {
  const AnswerActions({super.key, required this.turn, required this.handlers});

  final ChatTurn turn;
  final TurnHandlers handlers;

  @override
  State<AnswerActions> createState() => _AnswerActionsState();
}

class _AnswerActionsState extends State<AnswerActions> {
  static const _reasons = ['사실과 달라요', '원하던 답이 아니에요', '너무 길어요', '화면이 이상해요'];

  /// Asks why, after a thumbs down.
  bool _asking = false;
  String? _reason;
  int _pops = 0;

  ChatTurn get _turn => widget.turn;

  void _rate(String value) {
    HapticFeedback.lightImpact();
    final next = _turn.feedback == value ? null : value;
    setState(() {
      _pops++;
      _asking = next == 'DOWN';
      _reason = null;
    });
    unawaited(widget.handlers.chat.rate(_turn, next));
  }

  void _because(String reason) {
    HapticFeedback.selectionClick();
    setState(() {
      _reason = reason;
      _asking = false;
    });
    unawaited(widget.handlers.chat.rate(_turn, 'DOWN', reason: reason));
    widget.handlers.toast('알려 주셔서 고마워요', done: true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final feedback = _turn.feedback;
    final canRate = _turn.canRate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _IconAction(
              label: '답 복사',
              icon: Icons.copy_rounded,
              onPressed: () {
                HapticFeedback.selectionClick();
                final names = EntityNames(
                  _turn.entities,
                  elsewhere: widget.handlers.chat.entity,
                );
                Clipboard.setData(
                  ClipboardData(text: nameRefs(_turn.answerText, names)),
                );
                widget.handlers.toast('답을 복사했어요', done: true);
              },
            ),
            if (canRate) ...[
              _IconAction(
                label: '좋아요',
                icon: feedback == 'UP'
                    ? Icons.thumb_up_rounded
                    : Icons.thumb_up_outlined,
                selected: feedback == 'UP',
                pop: feedback == 'UP' ? _pops : 0,
                onPressed: () => _rate('UP'),
              ),
              _IconAction(
                label: '별로예요',
                icon: feedback == 'DOWN'
                    ? Icons.thumb_down_rounded
                    : Icons.thumb_down_outlined,
                selected: feedback == 'DOWN',
                pop: feedback == 'DOWN' ? _pops : 0,
                onPressed: () => _rate('DOWN'),
              ),
              const SizedBox(width: 6),
              AnimatedOpacity(
                opacity: feedback == 'UP' ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: Text(
                  '고마워요!',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.success,
                  ),
                ),
              ),
            ],
          ],
        ),
        AppAnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: AssistantMotion.arrive,
          alignment: Alignment.topLeft,
          child: _asking && feedback == 'DOWN'
              ? Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '어떤 점이 아쉬웠나요?',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final reason in _reasons)
                            PillButton(
                              label: reason,
                              dense: true,
                              selected: _reason == reason,
                              onPressed: () => _because(reason),
                            ),
                        ],
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.selected = false,
    this.pop = 0,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool selected;

  /// Changes each time it is pressed on, to pop the icon.
  final int pop;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      // Named once: the tooltip is for eyes, the label for screen readers.
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: 22,
          child: SizedBox(
            width: 40,
            height: 44,
            child: Center(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(pop),
                tween: Tween(begin: pop == 0 || reduced ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 500),
                builder: (context, t, child) {
                  // Grows past its size and settles back.
                  final scale = t < .55
                      ? .5 + (1.3 - .5) * (t / .55)
                      : 1.3 - .3 * ((t - .55) / .45);
                  return Transform.scale(
                    scale: pop == 0 ? 1 : scale,
                    child: child,
                  );
                },
                child: Icon(
                  icon,
                  size: 18,
                  color: selected ? colors.accent : colors.icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// That the assistant remembered something, leading to what it remembers.
class MemoryChip extends StatelessWidget {
  const MemoryChip({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Semantics(
      button: true,
      label: '기억한 내용 보기',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: colors.accentSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.accent.withValues(alpha: .18)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: colors.accentInk,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '기억했어요 · 기억과 설정에서 볼 수 있어요',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.accentInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colors.accentInk,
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

/// A rounded button for small choices.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.dense = false,
    this.selected = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool dense;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final height = dense ? 36.0 : 44.0;
    final button = Material(
      color: selected ? colors.accentSurface : colors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? colors.accent.withValues(alpha: .4)
              : colors.cardBorder,
        ),
      ),
      child: InkWell(
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height, minWidth: height),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: dense ? 12 : 16,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: colors.text),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? colors.accentInk : colors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(button: true, enabled: onPressed != null, child: button);
  }
}

/// A line between turns asked at different times.
class TimeDivider extends StatelessWidget {
  const TimeDivider({super.key, required this.time, this.now});

  final DateTime time;
  final DateTime? now;

  static String label(DateTime time, [DateTime? now]) {
    final today = now ?? DateTime.now();
    final day = DateTime(time.year, time.month, time.day);
    final days = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(day).inDays;
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final clock =
        '${time.hour < 12 ? '오전' : '오후'} $hour:${time.minute.toString().padLeft(2, '0')}';
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final date = switch (days) {
      0 => '오늘',
      1 => '어제',
      _ when time.year == today.year =>
        '${time.month}월 ${time.day}일 (${weekdays[time.weekday - 1]})',
      _ => '${time.year}년 ${time.month}월 ${time.day}일',
    };
    return '$date $clock';
  }

  /// Turns this far apart, or on different days, get a line between them.
  static bool between(DateTime? before, DateTime after) {
    if (before == null) return true;
    final sameDay =
        before.year == after.year &&
        before.month == after.month &&
        before.day == after.day;
    return !sameDay ||
        after.difference(before).abs() > const Duration(hours: 3);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final line = Expanded(child: Container(height: 1, color: colors.rule));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            line,
            Container(
              // Wide text wraps, with some of the line left on either side.
              constraints: BoxConstraints(maxWidth: constraints.maxWidth - 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                label(time, now),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.icon,
                ),
              ),
            ),
            line,
          ],
        ),
      ),
    );
  }
}
