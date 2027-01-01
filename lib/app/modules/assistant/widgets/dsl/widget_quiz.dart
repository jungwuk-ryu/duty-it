import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class QuizChoice {
  const QuizChoice(this.label, this.value);

  final String label;
  final Object? value;
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.prompt,
    required this.choices,
    required this.answer,
    this.explanation,
  });

  final String id;
  final String prompt;
  final List<QuizChoice> choices;
  final Object? answer;
  final String? explanation;

  bool isRight(Object? value) => WidgetExpressions.valueEquals(value, answer);

  QuizChoice? get rightChoice {
    for (final choice in choices) {
      if (isRight(choice.value)) return choice;
    }
    return null;
  }

  /// An O/X question: its two choices read as O and X.
  bool get trueFalse {
    if (choices.length != 2) return false;
    final labels = choices
        .map((choice) => choice.label.trim().toUpperCase())
        .toSet();
    return labels.containsAll(const {'O', 'X'});
  }
}

/// A quiz node's questions.
class QuizData {
  const QuizData({
    required this.questions,
    this.title,
    this.reviewPrompt,
    this.passRatio = .6,
  });

  static QuizData? read(Map<String, dynamic> node) {
    final questions = <QuizQuestion>[];
    for (final (index, raw) in asJsonList(node['questions']).indexed) {
      final map = asJsonMap(raw);
      if (map == null) continue;
      final choices = <QuizChoice>[
        for (final choice in asJsonList(map['choices']))
          if (asJsonMap(choice) case final c?)
            QuizChoice(
              asText(c['label']) ?? '',
              WidgetExpressions.normalize(c['value']),
            ),
      ];
      final prompt = asText(map['prompt'])?.trim();
      if (choices.length < 2 || prompt == null || prompt.isEmpty) continue;
      questions.add(
        QuizQuestion(
          id: asText(map['id']) ?? 'q${index + 1}',
          prompt: prompt,
          choices: choices,
          answer: WidgetExpressions.normalize(map['answer']),
          explanation: asText(map['explanation'])?.trim(),
        ),
      );
    }
    if (questions.isEmpty) return null;
    final ratio = switch (node['passRatio']) {
      final num value when value >= 0 && value <= 1 => value.toDouble(),
      _ => .6,
    };
    final review = asText(node['reviewPrompt'])?.trim();
    return QuizData(
      questions: questions,
      title: asText(node['title'])?.trim(),
      reviewPrompt: review == null || review.isEmpty ? null : review,
      passRatio: ratio,
    );
  }

  final List<QuizQuestion> questions;
  final String? title;
  final String? reviewPrompt;
  final double passRatio;
}

/// One question at a time: the answer shows at once, with why, and at the
/// end the score, a way to try again, and a question about what was missed.
class WidgetQuiz extends StatefulWidget {
  const WidgetQuiz({
    super.key,
    required this.data,
    required this.progress,
    required this.onReview,
    this.showTitle = true,
    this.keepInView,
    this.onChanged,
  });

  final QuizData data;
  final QuizProgress progress;

  /// The user answered, moved on, or started over.
  final VoidCallback? onChanged;

  /// False when the card around the quiz shows its title: the count, and how
  /// many are right and wrong, then follow the progress bar.
  final bool showTitle;

  /// Brings into sight what an answer opened, and what comes next.
  final void Function(BuildContext target)? keepInView;

  /// Asks the assistant about the questions missed, as [QuizData.reviewPrompt]
  /// with `wrong` filled in.
  final void Function(List<QuizQuestion> wrong) onReview;

  @override
  State<WidgetQuiz> createState() => _WidgetQuizState();
}

class _WidgetQuizState extends State<WidgetQuiz> {
  QuizProgress get _progress => widget.progress;
  List<QuizQuestion> get _questions => widget.data.questions;

  /// Which way the questions move: forward, or back to the start.
  bool _forward = true;

  /// Set once the user has moved on, so that each page shown after that is
  /// brought into sight as it arrives; the first one, shown with the
  /// answer, is not.
  bool _moved = false;

  void _answer(QuizQuestion question, Object? value) {
    if (_progress.answers.containsKey(question.id)) return;
    final right = question.isRight(value);
    if (right) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    setState(() => _progress.answers[question.id] = value);
    widget.onChanged?.call();
  }

  void _next() {
    // The question before still takes taps while it slides away: tapping its
    // button twice must not pass over one not answered yet.
    final index = math.min(_progress.index, _questions.length - 1);
    if (_progress.finished ||
        !_progress.answers.containsKey(_questions[index].id)) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _forward = true;
      _moved = true;
      if (_progress.index >= _questions.length - 1) {
        _progress.finished = true;
      } else {
        _progress.index++;
      }
    });
    widget.onChanged?.call();
  }

  void _restart() {
    HapticFeedback.selectionClick();
    setState(() {
      _forward = false;
      _moved = true;
      _progress.restart();
    });
    widget.onChanged?.call();
  }

  List<QuizQuestion> get _wrong => [
    for (final question in _questions)
      if (_progress.answers.containsKey(question.id) &&
          !question.isRight(_progress.answers[question.id]))
        question,
  ];

  int get _score =>
      _questions.where((q) => q.isRight(_progress.answers[q.id])).length;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final total = _questions.length;
    final done = _progress.finished;
    final index = math.min(_progress.index, total - 1);
    final answered = _progress.answers.length;
    final reduced = AssistantMotion.reduced(context);
    final title = widget.data.title;

    final countStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: colors.muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final count = Text(
      done ? '$total문제 완료' : '${index + 1} / $total',
      style: countStyle,
    );
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: total == 0 ? 0 : answered / total),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 500),
        curve: AssistantMotion.arrive,
        builder: (context, value, _) => LinearProgressIndicator(
          value: value,
          minHeight: 5,
          color: colors.accent,
          backgroundColor: colors.fill,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTitle) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  AppUtils.keepWords(
                    title == null || title.isEmpty ? '퀴즈' : title,
                  ),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
              ),
              count,
            ],
          ),
          const SizedBox(height: 8),
          bar,
        ] else ...[
          bar,
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: count),
              Text('정답 $_score · 오답 ${_wrong.length}', style: countStyle),
            ],
          ),
        ],
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 420),
          switchInCurve: AssistantMotion.arrive,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey(done ? 'result' : 'q$index');
            final from = (incoming == _forward) ? .18 : -.18;
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: Offset(from, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: _arriving(
            done
                ? _result(colors)
                : _question(colors, _questions[index], index),
          ),
        ),
      ],
    );
  }

  /// [child], brought into sight once it shows after the user moved on.
  /// Always the same kind of widget, so that only a new page, not a page
  /// answered, starts the switch from one to the next.
  Widget _arriving(Widget child) => _Arrival(
    key: child.key,
    onArrive: _moved ? widget.keepInView : null,
    child: child,
  );

  Widget _question(AssistantColors colors, QuizQuestion question, int index) {
    final picked = _progress.answers.containsKey(question.id);
    final value = _progress.answers[question.id];
    final right = picked && question.isRight(value);
    final explanation = question.explanation;
    final reduced = AssistantMotion.reduced(context);
    final last = index == _questions.length - 1;

    Widget choice(QuizChoice choice, {bool big = false}) {
      final chosen =
          picked && WidgetExpressions.valueEquals(choice.value, value);
      final correct = question.isRight(choice.value);
      final (background, border, ink) = !picked
          ? (colors.surface, colors.cardBorder, colors.text)
          : correct
          ? (colors.successSurface, colors.success, colors.success)
          : chosen
          ? (
              colors.tone('danger').$2,
              colors.tone('danger').$1,
              colors.tone('danger').$1,
            )
          : (colors.surface, colors.cardBorder, colors.disabled);
      final mark = picked && (correct || chosen)
          ? Icon(
              correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: big ? 22 : 18,
              color: ink,
            )
          : null;
      final onTap = picked ? null : () => _answer(question, choice.value);
      return Semantics(
        button: true,
        selected: chosen,
        label:
            '${choice.label}${picked && correct ? ', 정답' : ''}${chosen && !correct ? ', 고른 답, 오답' : ''}',
        onTap: onTap,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: AssistantMotion.press,
            constraints: BoxConstraints(minHeight: big ? 88 : 48),
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: big ? 12 : 11,
            ),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: border,
                width: picked && (correct || chosen) ? 1.5 : 1,
              ),
            ),
            child: big
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        choice.label.trim().toUpperCase() == 'O' ? '○' : '✕',
                        style: TextStyle(
                          fontSize: 30,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      ?mark,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppUtils.keepWords(choice.label),
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.45,
                            fontWeight: chosen || (picked && correct)
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: ink,
                          ),
                        ),
                      ),
                      if (mark != null) ...[const SizedBox(width: 8), mark],
                    ],
                  ),
          ),
        ),
      );
    }

    return Column(
      key: ValueKey('q$index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppUtils.keepWords('Q${index + 1}. ${question.prompt}'),
          style: TextStyle(
            fontSize: 16,
            height: 1.55,
            fontWeight: FontWeight.w700,
            color: colors.text,
          ),
        ),
        const SizedBox(height: 12),
        if (question.trueFalse)
          Row(
            children: [
              for (final (i, item) in question.choices.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: choice(item, big: true)),
              ],
            ],
          )
        else
          for (final (i, item) in question.choices.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            choice(item),
          ],
        Builder(
          builder: (context) => AppAnimatedSize(
            duration: const Duration(milliseconds: 380),
            curve: AssistantMotion.arrive,
            alignment: Alignment.topCenter,
            // Once open, why and what next are brought into sight.
            onEnd: () {
              if (picked) widget.keepInView?.call(context);
            },
            child: !picked
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                            decoration: BoxDecoration(
                              color: right
                                  ? colors.successSurface
                                  : colors.subtleFill,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppUtils.keepWords(
                                    right
                                        ? '정답이에요!'
                                        : '아쉬워요. 정답은 ${question.rightChoice?.label ?? '–'}',
                                  ),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: right ? colors.success : colors.text,
                                  ),
                                ),
                                if (explanation != null &&
                                    explanation.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    AppUtils.keepWords(explanation),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.6,
                                      color: colors.secondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        CardButton(
                          label: last ? '결과 보기' : '다음 문제',
                          tone: CardButtonTone.strong,
                          height: 46,
                          onPressed: _next,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _result(AssistantColors colors) {
    final total = _questions.length;
    final score = _score;
    final passed = total > 0 && score / total >= widget.data.passRatio - 1e-9;
    final wrong = _wrong;
    final perfect = score == total;
    return Column(
      key: const ValueKey('result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(
            color: passed ? colors.successSurface : colors.subtleFill,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: AssistantMotion.reduced(context)
                      ? score.toDouble()
                      : 0,
                  end: score.toDouble(),
                ),
                duration: const Duration(milliseconds: 800),
                curve: AssistantMotion.arrive,
                builder: (context, value, _) => Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${value.round()}',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: passed ? colors.success : colors.text,
                        ),
                      ),
                      TextSpan(
                        text: ' / $total',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  AppUtils.keepWords(
                    perfect
                        ? '모두 맞혔어요! 완벽해요'
                        : passed
                        ? '통과예요! 틀린 ${wrong.length}문제만 다시 볼까요?'
                        : '조금만 더 해 봐요. 틀린 문제를 다시 보면 금방 늘어요',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: colors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (wrong.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            '틀린 문제',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 6),
          for (final question in wrong.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                AppUtils.keepWords('• ${question.prompt}'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: colors.secondary,
                ),
              ),
            ),
          if (wrong.length > 5)
            Text(
              '외 ${wrong.length - 5}문제',
              style: AssistantText.caption(colors),
            ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CardButton(
                label: '다시 풀기',
                icon: Icons.refresh_rounded,
                height: 46,
                onPressed: _restart,
              ),
            ),
            if (wrong.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: CardButton(
                  label: '틀린 문제 복습',
                  icon: Icons.auto_awesome_rounded,
                  tone: CardButtonTone.accent,
                  height: 46,
                  onPressed: () => widget.onReview(wrong),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Calls [onArrive] once, just after it first shows.
class _Arrival extends StatefulWidget {
  const _Arrival({super.key, required this.onArrive, required this.child});

  final void Function(BuildContext target)? onArrive;
  final Widget child;

  @override
  State<_Arrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<_Arrival> {
  @override
  void initState() {
    super.initState();
    final onArrive = widget.onArrive;
    if (onArrive == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onArrive(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
