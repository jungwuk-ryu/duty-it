import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A page that asks one thing: the question over its answers, and below them,
/// always in sight, what they come to and the way on.
class QuestionPage extends StatefulWidget {
  const QuestionPage({
    super.key,
    required this.title,
    required this.question,
    this.note,
    required this.sections,
    this.sectionGap = 32,
    this.outcome,
    this.outcomeAt,
    this.isOutcomeAsking = false,
    required this.button,
    this.actions,
    this.onBack = AppUtils.back,
    this.controller,
  });

  /// The app bar's, once the page's own [question] is under it.
  final String title;
  final String question;

  /// A line under the [question].
  final String? note;

  /// One with a [LocalKey] stays what it is where others come before it: a
  /// field in it keeps what somebody is writing.
  final List<Widget> sections;

  /// How far each section is from what is above it.
  final double sectionGap;

  /// Over the [button] while there is room for it.
  final Widget? outcome;

  /// Which of the [sections] the [outcome] comes before without that room;
  /// null for after all of them.
  final int? outcomeAt;

  /// Whether the [outcome] is something to answer about what is in sight. It
  /// takes the place of the [button] then, where there is no room for both.
  final bool isOutcomeAsking;
  final Widget button;
  final Widget? actions;
  final VoidCallback onBack;

  /// Scrolls the [sections].
  final ScrollController? controller;

  @override
  State<QuestionPage> createState() => _QuestionPageState();
}

class _QuestionPageState extends State<QuestionPage> {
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
      actions: widget.actions,
      onBack: widget.onBack,
      body: DisplayFeatureSubScreen(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // On a short screen or with large text the outcome would take
            // the room of what it is about, so it goes along with that.
            final keepsOutcome =
                constraints.maxHeight >=
                MediaQuery.textScalerOf(context).scale(480);
            final isAlone =
                !keepsOutcome &&
                widget.outcome != null &&
                widget.isOutcomeAsking;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: inPane(
                      _answers(hasOutcome: !keepsOutcome && !isAlone),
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
                        child: isAlone
                            ? ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: constraints.maxHeight * .6,
                                ),
                                child: SingleChildScrollView(
                                  child: widget.outcome,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 12,
                                children: [
                                  if (keepsOutcome) ?widget.outcome,
                                  widget.button,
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

  Widget _answers({required bool hasOutcome}) {
    final outcomeAt = widget.outcomeAt ?? widget.sections.length;
    return ListView(
      controller: widget.controller,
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
        if (widget.note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              AppUtils.keepWords(note),
              semanticsLabel: note,
              style: TextStyle(
                color: context.colors.secondaryText,
                fontSize: 15,
                height: 1.5,
              ),
            ),
          ),
        for (final section in [
          ...widget.sections.take(outcomeAt),
          if (hasOutcome) ?widget.outcome,
          ...widget.sections.skip(outcomeAt),
        ])
          Padding(
            key: switch (section.key) {
              final LocalKey key => key,
              _ => null,
            },
            padding: EdgeInsets.only(top: widget.sectionGap),
            child: section,
          ),
      ],
    );
  }
}
