import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';

class ListPageIntro extends StatelessWidget {
  final String title;

  /// A way onward that sits at the end of the title's line.
  final Widget? trailing;

  /// Lists the page switches between, named as tabs in place of [title].
  /// The one shown is underlined; the others are dimmed.
  final List<String>? tabs;
  final int selectedTab;
  final ValueChanged<int>? onTabSelected;

  const ListPageIntro({super.key, required this.title, this.trailing})
    : tabs = null,
      selectedTab = 0,
      onTabSelected = null;

  const ListPageIntro.tabs({
    super.key,
    required List<String> this.tabs,
    required this.selectedTab,
    required ValueChanged<int> this.onTabSelected,
    this.trailing,
  }) : title = '';

  static const double _titleSize = 24;
  static const double _titleLineHeight = 1.35;
  static const _titleStyle = TextStyle(
    fontSize: _titleSize,
    fontWeight: FontWeight.w700,
    height: _titleLineHeight,
  );

  @override
  Widget build(BuildContext context) {
    final tabs = this.tabs;
    return LayoutBuilder(
      builder: (context, constraints) {
        final top = AdaptiveLayout.isWide(context, constraints.maxWidth)
            ? 8.0
            : 22.0;
        return Padding(
          // Tabs reach a little above their text, which stays where a plain
          // title's would.
          padding: tabs == null
              ? EdgeInsets.only(top: top, bottom: 2)
              : EdgeInsets.only(top: top - _TitleTabs.inset),
          child: Row(
            children: [
              Expanded(
                child: tabs == null
                    ? Text(
                        title,
                        style: _titleStyle.copyWith(color: context.colors.text),
                      )
                    : _TitleTabs(
                        titles: tabs,
                        selected: selectedTab,
                        onSelected: onTabSelected!,
                      ),
              ),
              ?trailing,
            ],
          ),
        );
      },
    );
  }
}

class _TitleTabs extends StatefulWidget {
  const _TitleTabs({
    required this.titles,
    required this.selected,
    required this.onSelected,
  });

  /// How far a tab reaches above and below its text; the underline sits at
  /// the bottom of that reach.
  static const double inset = 6;
  static const double _height =
      ListPageIntro._titleSize * ListPageIntro._titleLineHeight + inset * 2;

  final List<String> titles;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<_TitleTabs> createState() => _TitleTabsState();
}

class _TitleTabsState extends State<_TitleTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: widget.titles.length,
    initialIndex: widget.selected,
    animationDuration: const Duration(milliseconds: 220),
    vsync: this,
  );

  @override
  void didUpdateWidget(_TitleTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switched from elsewhere, such as a push about the other list.
    if (widget.selected != _tabs.index) _tabs.animateTo(widget.selected);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Dark mode's muted text sits too close to its text to tell them apart.
    final dimmed = Theme.of(context).brightness == Brightness.dark
        ? colors.disabled
        : colors.muted;
    return TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: EdgeInsets.zero,
      labelPadding: const EdgeInsets.only(right: 20),
      labelStyle: ListPageIntro._titleStyle,
      unselectedLabelStyle: ListPageIntro._titleStyle,
      labelColor: colors.text,
      unselectedLabelColor: dimmed,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorAnimation: TabIndicatorAnimation.linear,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(width: 3, color: colors.accent),
        borderRadius: BorderRadius.circular(1.5),
      ),
      dividerHeight: 0,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      onTap: widget.onSelected,
      tabs: [
        for (final title in widget.titles)
          Tab(height: _TitleTabs._height, text: title),
      ],
    );
  }
}
