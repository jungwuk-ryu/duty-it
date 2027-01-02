import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:duty_it/app/widgets/turning_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The frame of a sheet that changes one of a list's conditions, or anything
/// else in a few choices. Its button stays in reach while the choices scroll.
class ConditionSheet extends StatelessWidget {
  const ConditionSheet({
    super.key,
    required this.title,
    this.children = const [],
    this.body,
    this.page,
    this.note,
    this.leading,
    this.trailing,
    this.onBack,
    this.rowCount = 0,
    this.rowBuilder,
    this.onApply,
    this.applyLabel = '적용하기',
    this.canApply = true,
    this.isBusy = false,
    this.footer,
    this.reachesEdges = false,
  }) : assert(rowBuilder == null || !reachesEdges),
       assert(body == null || rowBuilder == null);

  /// The sheets of the duty space float: they stand off the edges of a phone,
  /// with a larger title and a button that closes them.
  ///
  /// A sheet that [keepsPageInUse] lets the calendar beside it be touched,
  /// where the window has room for both. On a phone that is half folded it
  /// stands on the other side of the fold.
  static Future<T?> show<T>(
    BuildContext context,
    WidgetBuilder builder, {
    bool keepsPageInUse = false,
    bool floats = true,
  }) => showDuitBottomSheet<T>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: builder,
    anchorPoint: keepsPageInUse ? const Offset(double.maxFinite, 0) : null,
    keepsPageInUse: keepsPageInUse,
    floats: floats,
  );

  final String title;
  final List<Widget> children;

  /// In place of the [children]: scrolls by itself, while the title stays in
  /// sight above it. See [bodyPadding].
  final Widget? body;

  /// Where a sheet has one page after another, which one this is. The title
  /// turns with them.
  final int? page;

  /// A line under the title on what the choices bring.
  final String? note;

  /// A picture of what the title names.
  final Widget? leading;

  /// Controls beside the title.
  final Widget? trailing;

  /// Goes back to what this one came out of, in the same sheet.
  final VoidCallback? onBack;

  /// More rows under [children] than are worth building at once.
  final int rowCount;
  final IndexedWidgetBuilder? rowBuilder;

  /// Null while a choice applies itself.
  final VoidCallback? onApply;
  final String applyLabel;

  /// Off while something the choice needs is missing.
  final bool canApply;

  /// The button waits for what it started.
  final bool isBusy;

  /// Stays in reach above the button.
  final Widget? footer;

  /// Whether the [children] keep from the sides themselves. A row that scrolls
  /// sideways can run on to the edges then.
  final bool reachesEdges;

  bool get _hasFoot => footer != null || onApply != null;

  @override
  Widget build(BuildContext context) {
    final shape = SheetScope.of(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        _frame(context, shape),
        // In reach wherever the sheet has been scrolled to, and in line with
        // the title or the controls beside it.
        if (shape != SheetShape.edge)
          Positioned(
            top:
                (trailing == null ? 9.5 : 20) +
                (shape == SheetShape.float ? 8 : 0),
            right: shape == SheetShape.float ? 6 : 12,
            child: _RoundButton(
              icon: Icons.close_rounded,
              tooltip: '닫기',
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
      ],
    );
  }

  Widget _frame(BuildContext context, SheetShape shape) => SafeArea(
    top: false,
    // Without a button the rows themselves run on to the edge of the screen.
    bottom: _hasFoot,
    // Above the keyboard, while something is typed in it.
    minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppBottomSheetHandle(),
        Flexible(
          // The button stays at the foot of a column.
          fit: shape == SheetShape.side && _hasFoot
              ? FlexFit.tight
              : FlexFit.loose,
          child: _body(context, hasClose: shape != SheetShape.edge),
        ),
        if (footer case final footer?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: footer,
          ),
        if (onApply case final onApply?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: AppNormalButton(
              text: applyLabel,
              enabled: canApply,
              loading: isBusy,
              onTap: onApply,
            ),
          ),
      ],
    ),
  );

  static const _sides = EdgeInsets.symmetric(horizontal: 20);

  /// Around what scrolls in the [body] of a sheet without a button.
  static EdgeInsets bodyPadding(BuildContext context) =>
      EdgeInsets.fromLTRB(20, 0, 20, 12 + MediaQuery.paddingOf(context).bottom);

  Widget _body(BuildContext context, {required bool hasClose}) {
    final colors = context.colors;
    final floats = SheetScope.floatsIn(context);
    final bottom = _hasFoot ? 12.0 : 12 + MediaQuery.paddingOf(context).bottom;
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: (reachesEdges || body != null ? _sides : EdgeInsets.zero)
              .add(EdgeInsets.only(right: hasClose ? _RoundButton.room : 0)),
          child: Row(
            crossAxisAlignment: leading == null
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (onBack case final onBack?) ...[
                // As far from the edge as what is under it, and in line with
                // the button that closes the sheet.
                Transform.translate(
                  offset: Offset(-6, floats ? -10 : -8),
                  child: _RoundButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 24,
                    tooltip: '뒤로',
                    onTap: onBack,
                  ),
                ),
                const SizedBox(width: 2),
              ],
              if (leading case final leading?) ...[
                leading,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: _TurningTitle(
                  page: page,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        // Large text needs more than one line for it.
                        MediaQuery.textScalerOf(context).scale(1) > 1.35
                            ? AppUtils.keepWords(title)
                            : title,
                        semanticsLabel: title,
                        style: floats
                            ? TextStyle(
                                color: colors.text,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.77,
                                height: 1.25,
                              )
                            : TextStyle(
                                color: colors.text,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.3,
                                height: 1.4,
                              ),
                      ),
                    ),
                    if (note case final note?)
                      Padding(
                        padding: EdgeInsets.only(top: floats ? 3 : 0),
                        child: Text(
                          note,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 14,
                            fontWeight: floats ? FontWeight.w600 : null,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    );
    if (body case final body?) {
      return _PinnedHead(page: page, head: head, body: body);
    }
    final rowBuilder = this.rowBuilder;
    if (rowBuilder == null) {
      return SingleChildScrollView(
        primary: false,
        padding: reachesEdges
            ? EdgeInsets.only(bottom: bottom)
            : EdgeInsets.fromLTRB(20, 0, 20, bottom),
        child: head,
      );
    }
    return CustomScrollView(
      primary: false,
      shrinkWrap: true,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(child: head),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
          sliver: SliverList.builder(
            itemCount: rowCount,
            itemBuilder: rowBuilder,
          ),
        ),
      ],
    );
  }
}

/// A title that stays where it is, with a line under it once something has gone
/// behind it.
class _PinnedHead extends StatefulWidget {
  const _PinnedHead({
    required this.page,
    required this.head,
    required this.body,
  });

  final int? page;

  final Widget head;
  final Widget body;

  @override
  State<_PinnedHead> createState() => _PinnedHeadState();
}

class _PinnedHeadState extends State<_PinnedHead> {
  bool _isScrolled = false;

  @override
  void didUpdateWidget(_PinnedHead oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another page starts at its top.
    if (widget.page != oldWidget.page) _isScrolled = false;
  }

  bool _onScroll(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return false;
    final isScrolled = metrics.pixels > 0;
    if (isScrolled != _isScrolled) {
      // A page that comes in tells how it is laid out while it is.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _isScrolled = isScrolled);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _isScrolled
                  ? context.colors.border
                  : context.colors.border.withValues(alpha: 0),
            ),
          ),
        ),
        child: widget.head,
      ),
      Flexible(
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (note) => _onScroll(note.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (note) => _onScroll(note.metrics),
            child: widget.body,
          ),
        ),
      ),
    ],
  );
}

/// The title and what is under it. Those of another page push them aside.
class _TurningTitle extends StatefulWidget {
  const _TurningTitle({required this.page, required this.children});

  final int? page;
  final List<Widget> children;

  @override
  State<_TurningTitle> createState() => _TurningTitleState();
}

class _TurningTitleState extends State<_TurningTitle> {
  bool _goesOn = true;

  @override
  void didUpdateWidget(_TurningTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.page, widget.page) case (final before?, final page?)
        when page != before) {
      _goesOn = page > before;
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.children,
    );
    final page = widget.page;
    if (page == null) return title;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : TurningPages.duration,
        switchInCurve: TurningPages.curve,
        switchOutCurve: TurningPages.curve.flipped,
        layoutBuilder: (current, before) => Stack(
          alignment: AlignmentDirectional.topStart,
          children: [
            for (final each in before) Positioned.fill(child: each),
            ?current,
          ],
        ),
        transitionBuilder: (child, animation) => SlideTransition(
          position: Tween(
            begin: Offset((child.key == ValueKey(page)) == _goesOn ? 1 : -1, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
        child: SizedBox(
          key: ValueKey(page),
          width: double.infinity,
          child: title,
        ),
      ),
    );
  }
}

/// Closes a sheet that stands free of the edges, or goes back within it.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconSize = 18,
  });

  final IconData icon;
  final double iconSize;
  final String tooltip;
  final VoidCallback onTap;

  /// What it takes of the title's line.
  static const room = 38.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final floats = SheetScope.floatsIn(context);
    final size = floats ? 36.0 : 32.0;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: colors.mutedSurface,
        foregroundColor: floats ? colors.text : colors.secondaryText,
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: Icon(icon, size: iconSize),
    );
  }
}

/// A choice in words, with a line on what it brings.
class ConditionOption extends StatelessWidget {
  const ConditionOption({
    super.key,
    required this.title,
    this.note,
    required this.isSelected,
    required this.onTap,
    this.isExclusive = true,
    this.icon,
  });

  final String title;
  final String? note;
  final bool isSelected;
  final VoidCallback onTap;

  /// Whether choosing it takes the place of another.
  final bool isExclusive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final option = InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: colors.accent),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? colors.accent : colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  if (note case final note?)
                    Text(
                      note,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              Icons.check_rounded,
              size: 22,
              color: isSelected ? colors.accent : Colors.transparent,
            ),
          ],
        ),
      ),
    );
    return MergeSemantics(
      child: isExclusive
          ? RadioSemantics(isChosen: isSelected, child: option)
          : Semantics(
              button: true,
              checked: isSelected,
              // Without it iOS reads a switch that cannot be used.
              enabled: true,
              child: option,
            ),
    );
  }
}
