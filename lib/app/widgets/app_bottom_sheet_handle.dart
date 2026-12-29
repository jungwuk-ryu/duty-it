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
    // A sheet that stands free of the bottom edge has nothing to be pulled by.
    if (SheetScope.of(context) != SheetShape.edge) {
      return SizedBox(height: topPadding + bottomPadding - 4);
    }
    return Padding(
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      child: Center(
        child: SizedBox(
          width: 48,
          height: 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.disabled,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}
