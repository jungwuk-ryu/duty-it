import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/material.dart';

/// Leads to a new item out of a photo. It comes before the items there are,
/// wherever one can be chosen.
class MakeItemCell extends StatelessWidget {
  const MakeItemCell({super.key, required this.onTap, this.counts = false});

  final VoidCallback onTap;

  /// Whether it tells how many there are, and how many there is room for.
  final bool counts;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final slots = PlusService.current?.itemSlots;
    final count = DecorBook.current?.decor.value.own.length ?? 0;
    return TrayCell(
      label:
          '사진으로 내 스티커 만들기'
          '${slots == null ? '' : ', $slots칸 중 $count칸 씀'}',
      isOn: false,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_rounded, size: 24, color: colors.text),
          if (!counts || slots != null)
            Text(
              counts ? '$count/$slots' : '만들기',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
        ],
      ),
    );
  }
}
