import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';

/// The raised card shared by settings groups and the profile card: a solid
/// surface with a hairline rim and a soft, wide shadow.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child});

  static const radius = 20.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x47000000) : const Color(0x0D1F2937),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.border.withValues(alpha: .8)),
          borderRadius: BorderRadius.circular(radius),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// A card of related settings rows, divided by hairlines under the text.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  /// Stands above the card.
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Semantics(
              header: true,
              container: true,
              child: Text(
                title,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .2,
                  height: 1.40,
                ),
              ),
            ),
          ),
        SettingsCard(
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: colors.border.withValues(alpha: .7),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One settings row: an icon tile, a title with an optional description, and
/// a trailing control. The whole row is the touch target when [onTap] is set;
/// a row that isn't [enabled] is greyed out and ignores taps.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    this.icon,
    this.iconColor,
    this.mark,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
  }) : assert((icon == null) != (mark == null));

  static const _padding = 16.0;
  static const _iconGap = 14.0;

  /// Where the row's text starts, so group dividers line up beneath it.
  static const textInset = _padding + IconTile.size + _iconGap;

  final IconData? icon;

  /// For a row that has a color of its own.
  final Color? iconColor;

  /// A picture in place of the [icon] and its tile.
  final Widget? mark;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _padding, vertical: 12),
        child: Row(
          children: [
            if (icon case final icon?)
              IconTile(icon, enabled: enabled, color: iconColor)
            else
              SizedBox.square(
                dimension: IconTile.size,
                child: Center(child: mark),
              ),
            const SizedBox(width: _iconGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: enabled ? colors.text : colors.disabled,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.2,
                      height: 1.40,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      AppUtils.keepWords(subtitle!),
                      semanticsLabel: subtitle,
                      style: TextStyle(
                        color: enabled ? colors.muted : colors.disabled,
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) return row;

    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: SettingsInkWell(onTap: enabled ? onTap : null, child: row),
      ),
    );
  }
}

/// A quiet pressed highlight, without the Material ripple, for settings cards.
class SettingsInkWell extends StatelessWidget {
  const SettingsInkWell({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    splashFactory: NoSplash.splashFactory,
    highlightColor: context.colors.text.withValues(alpha: .05),
    child: child,
  );
}

/// A row that opens another page.
class SettingsChevron extends StatelessWidget {
  const SettingsChevron({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    Icons.chevron_right_rounded,
    size: 24,
    color: context.colors.disabled,
  );
}

/// A row that leaves the app, for a web page or the mail app.
class SettingsExternalLinkIcon extends StatelessWidget {
  const SettingsExternalLinkIcon({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    Icons.arrow_outward_rounded,
    size: 20,
    color: context.colors.disabled,
  );
}

/// A switch row. The whole row toggles, and reads as one switch to screen
/// readers; a toggle still in flight shows a spinner and ignores taps.
class SettingsToggleTile extends StatefulWidget {
  const SettingsToggleTile({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    required this.checked,
    required this.onToggle,
    this.enabled = true,
  });

  final IconData icon;

  /// For a row that has a color of its own.
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final bool checked;
  final Future<void> Function() onToggle;
  final bool enabled;

  @override
  State<SettingsToggleTile> createState() => _SettingsToggleTileState();
}

class _SettingsToggleTileState extends State<SettingsToggleTile> {
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy || !widget.enabled) return;
    setState(() => _busy = true);
    try {
      await widget.onToggle();
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        toggled: widget.checked,
        enabled: widget.enabled,
        child: SettingsInkWell(
          onTap: widget.enabled ? _toggle : null,
          child: SettingsTile(
            icon: widget.icon,
            iconColor: widget.iconColor,
            title: widget.title,
            subtitle: widget.subtitle,
            enabled: widget.enabled,
            // The row owns the gesture and the semantics; the switch only
            // shows the state, so one tap never toggles twice.
            trailing: IgnorePointer(
              child: ExcludeSemantics(
                child: AppToggleButton(
                  checked: widget.checked,
                  enabled: widget.enabled,
                  busy: _busy,
                  onTap: _toggle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
