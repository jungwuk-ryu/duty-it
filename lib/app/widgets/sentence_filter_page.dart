import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What to look for: every condition as cells to fill in, and below them,
/// always in sight, the sentence they make and how much it leaves.
class SentenceFilterPage extends StatefulWidget {
  const SentenceFilterPage({
    super.key,
    required this.title,
    required this.question,
    required this.sections,
    required this.sentence,
    required this.applyButton,
    required this.resetButton,
  });

  /// The app bar's, once the page's own [question] is under it.
  final String title;
  final String question;

  /// In the order the [sentence] has them.
  final List<Widget> sections;
  final Widget sentence;
  final Widget applyButton;
  final Widget resetButton;

  @override
  State<SentenceFilterPage> createState() => _SentenceFilterPageState();
}

class _SentenceFilterPageState extends State<SentenceFilterPage> {
  final _titleShown = ValueNotifier(false);

  @override
  void dispose() {
    _titleShown.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0) {
      _titleShown.value =
          notification.metrics.pixels >
          MediaQuery.textScalerOf(context).scale(40);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    Widget inPane(Widget child) => SafeArea(
      top: false,
      bottom: false,
      minimum: EdgeInsets.only(
        left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
        right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
      ),
      child: AdaptiveContent(maxWidth: 720, avoidFold: false, child: child),
    );

    return DuitDetailScaffold(
      title: ValueListenableBuilder(
        valueListenable: _titleShown,
        builder: (context, shown, title) => AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: title,
        ),
        child: Text(widget.title),
      ),
      actions: widget.resetButton,
      onBack: AppUtils.back,
      body: DisplayFeatureSubScreen(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // On a short screen or with large text the sentence would take
            // the room of what it is about, so it goes on after that.
            final keepsSentence =
                constraints.maxHeight >=
                MediaQuery.textScalerOf(context).scale(480);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: inPane(
                      _conditions(endsWithSentence: !keepsSentence),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    border: Border(
                      top: BorderSide(color: context.colors.border),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: inPane(
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            if (keepsSentence) widget.sentence,
                            widget.applyButton,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _conditions({required bool endsWithSentence}) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
    children: [
      Semantics(
        header: true,
        child: Text(
          AppUtils.keepWords(widget.question),
          semanticsLabel: widget.question,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -.7,
            height: 1.35,
          ),
        ),
      ),
      for (final section in [
        ...widget.sections,
        if (endsWithSentence) widget.sentence,
      ])
        Padding(padding: const EdgeInsets.only(top: 32), child: section),
    ],
  );
}

/// Takes every condition off, while there is one.
class FilterResetButton extends StatelessWidget {
  const FilterResetButton({super.key, required this.onReset});

  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Along Duo's side there is only the width of an icon.
    final isAtSide = DuoLayoutData.of(context).verticalBarEdge != null;
    return TextButton(
      onPressed: switch (onReset) {
        final onReset? => () {
          HapticFeedback.selectionClick();
          onReset();
        },
        null => null,
      },
      style: TextButton.styleFrom(
        foregroundColor: colors.text,
        disabledForegroundColor: colors.disabled,
        minimumSize: const Size.square(DuitAppBarActions.buttonExtent),
        padding: EdgeInsets.symmetric(horizontal: isAtSide ? 3 : 14),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      // No larger than the title beside it may get.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.34,
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '초기화',
            maxLines: 1,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// Words of a [FilterSentence], and whether they were picked.
typedef FilterPhrase = (String words, bool isPicked);

/// The conditions in one sentence, with what was picked in color.
class FilterSentence extends StatelessWidget {
  const FilterSentence({
    super.key,
    this.who,
    this.forWhom = '를 위한',
    required this.what,
    this.outcome,
  });

  /// On a line of its own. Null where nothing asks for whom it is.
  final FilterPhrase? who;

  /// What ties [who] to [what], with the particle that [who] takes.
  final String forWhom;
  final List<FilterPhrase> what;

  /// What to know of what it leaves, such as that it is nothing.
  final Widget? outcome;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final who = this.who;
    return AnimatedSize(
      duration: DuoMotion.durationOf(context) == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                for (final (words, isPicked) in [
                  if (who != null) ...[who, ('$forWhom\n', false)],
                  for (final (index, (words, isPicked)) in what.indexed)
                    (index == 0 ? words : ' $words', isPicked),
                ])
                  TextSpan(
                    text: AppUtils.keepWords(words),
                    style: TextStyle(color: isPicked ? colors.accent : null),
                  ),
              ],
            ),
            semanticsLabel: [
              if (who != null) '${who.$1}$forWhom',
              for (final (words, _) in what) words,
            ].join(' '),
            style: TextStyle(
              color: colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              height: 1.4,
            ),
          ),
          ?outcome,
        ],
      ),
    );
  }
}

/// Says that a filter leaves nothing, and offers a way out where there is
/// one.
class FilterLeavesNothing extends StatelessWidget {
  const FilterLeavesNothing(this.message, {super.key, this.wayOut});

  final String message;
  final ({String label, VoidCallback onTap})? wayOut;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            AppUtils.keepWords(message),
            semanticsLabel: message,
            style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
          ),
        ),
        if (wayOut case (:final label, :final onTap))
          TextButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 44),
              foregroundColor: colors.accent,
            ),
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}
