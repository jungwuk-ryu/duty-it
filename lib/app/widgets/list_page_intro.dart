import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';

class ListPageIntro extends StatelessWidget {
  final String title;
  final String description;

  /// A way onward that sits at the end of the title's line.
  final Widget? trailing;

  /// Lists the page can switch between, named in place of [title]. The one
  /// shown reads in full color; the others are dimmed and switch to theirs.
  final List<String>? titles;
  final int selectedTitle;
  final ValueChanged<int>? onTitleSelected;

  const ListPageIntro({
    super.key,
    required this.title,
    required this.description,
    this.trailing,
  }) : titles = null,
       selectedTitle = 0,
       onTitleSelected = null;

  const ListPageIntro.switcher({
    super.key,
    required List<String> this.titles,
    required this.selectedTitle,
    required ValueChanged<int> this.onTitleSelected,
    required this.description,
    this.trailing,
  }) : title = '';

  static const _titleStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  @override
  Widget build(BuildContext context) {
    final titles = this.titles;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = AdaptiveLayout.isWide(context, constraints.maxWidth);
        // Switchable titles take a taller tap area around the same text.
        final switcherInset = titles == null ? 0.0 : _SwitcherTitle.inset;
        return Padding(
          padding: EdgeInsets.only(
            top: (wide ? 8 : 22) - switcherInset,
            bottom: 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: titles == null
                        ? Text(
                            title,
                            style: _titleStyle.copyWith(
                              color: context.colors.text,
                            ),
                          )
                        : Wrap(
                            children: [
                              for (var i = 0; i < titles.length; i++)
                                _SwitcherTitle(
                                  title: titles[i],
                                  selected: i == selectedTitle,
                                  onTap: () => onTitleSelected!(i),
                                ),
                            ],
                          ),
                  ),
                  ?trailing,
                ],
              ),
              if (!wide) ...[
                SizedBox(height: 6 - switcherInset),
                _description(context, animate: titles != null),
              ],
            ],
          ),
        );
      },
    );
  }
}

extension on ListPageIntro {
  // A switch between lists fades one description into the next.
  Widget _description(BuildContext context, {required bool animate}) {
    final text = Text(
      description,
      key: ValueKey(description),
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.5),
    );
    if (!animate) return text;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      child: text,
    );
  }
}

class _SwitcherTitle extends StatelessWidget {
  const _SwitcherTitle({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  /// How far the tap area reaches above and below the title's text.
  static const double inset = 6;

  final String title;
  final bool selected;
  final VoidCallback onTap;

  // Dark mode's muted text sits too close to its text to tell them apart.
  static Color _dimmed(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? context.colors.disabled
      : context.colors.muted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: title,
      onTap: selected ? null : onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: selected ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, inset, 18, inset),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 150),
            style: ListPageIntro._titleStyle.copyWith(
              color: selected ? context.colors.text : _dimmed(context),
            ),
            child: Text(title),
          ),
        ),
      ),
    );
  }
}
