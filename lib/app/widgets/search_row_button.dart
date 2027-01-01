import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// A square beside a list's search, as tall and rounded as it is.
class SearchRowButton extends StatelessWidget {
  const SearchRowButton({
    super.key,
    required this.label,
    required this.isOn,
    required this.onTap,
    required this.child,
  });

  /// The way to a list's filter page, on while the list is kept to something
  /// that chips under its own controls say.
  SearchRowButton.filter({
    super.key,
    required this.isOn,
    required VoidCallback this.onTap,
  }) : label = '필터',
       child = Builder(
         builder: (context) => AppAssetIcon(
           asset: Assets.icons.filter.path,
           width: 19,
           height: 19,
           color: IconTheme.of(context).color,
         ),
       );

  final String label;
  final bool isOn;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // As one, or the button is read out without whether it is on.
    return MergeSemantics(
      child: Semantics(
        selected: isOn,
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            backgroundColor: isOn ? colors.accentSurface : colors.surface,
            foregroundColor: isOn ? colors.accent : colors.icon,
            side: BorderSide(color: isOn ? colors.accent : colors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
            padding: EdgeInsets.zero,
          ),
          icon: child,
        ),
      ),
    );
  }
}
