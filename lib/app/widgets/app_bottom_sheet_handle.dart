import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/widgets.dart';

class AppBottomSheetHandle extends StatelessWidget {
  const AppBottomSheetHandle({
    super.key,
    this.topPadding = 8,
    this.bottomPadding = 16,
  });

  final double topPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    // In a wide window a sheet is closed by its button.
    if (SheetScope.of(context) case SheetShape.card || SheetShape.side) {
      return SizedBox(height: topPadding + bottomPadding - 4);
    }
    final colors = context.colors;
    final floats = SheetScope.floatsIn(context);
    return Padding(
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      child: Center(
        child: SizedBox(
          width: floats ? 40 : 48,
          height: 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: floats
                  ? colors.text.withValues(alpha: .16)
                  : colors.disabled,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}
