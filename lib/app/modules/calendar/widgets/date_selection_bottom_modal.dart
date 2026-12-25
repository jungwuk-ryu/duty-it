import 'dart:math';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/date_selection_modal_controller.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

import 'package:get/get.dart';
import 'package:scroll_snap_list/scroll_snap_list.dart';

class DateSelectionBottomModal extends StatefulWidget {
  const DateSelectionBottomModal({super.key});

  @override
  State<DateSelectionBottomModal> createState() =>
      _DateSelectionBottomModalState();
}

class _DateSelectionBottomModalState extends State<DateSelectionBottomModal> {
  DateSelectionModalController get controller =>
      Get.find<DateSelectionModalController>();

  @override
  void initState() {
    Get.put(DateSelectionModalController());
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    Get.delete<DateSelectionModalController>();
  }

  @override
  Widget build(BuildContext context) {
    final itemExtent = max(
      50.0,
      MediaQuery.textScalerOf(context).scale(16) * 1.6 + 4,
    );
    final int startYear = 2000;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 13),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppBottomSheetHandle(),
          Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.center,
                child: Text(
                  "월 선택",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => AppUtils.back(),
                  child: AppAssetIcon(
                    asset: Assets.icons.close.path,
                    color: context.colors.muted,
                    width: 40,
                    height: 40,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 20),

          SizedBox(
            height: itemExtent * 3,
            child: Stack(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: itemExtent * 3,
                        child: ScrollSnapList(
                          scrollDirection: Axis.vertical,
                          itemCount: 100,
                          initialIndex: max(
                            controller.baseDate.year - startYear,
                            0,
                          ).toDouble(),
                          itemSize: itemExtent,
                          onItemFocus: (i) {
                            controller.selectedYear = startYear + i;
                          },
                          itemBuilder: (context, i) {
                            final year = startYear + i;

                            return SizedBox(
                              height: itemExtent,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Obx(() {
                                  bool selected =
                                      controller.selectedYear == year;
                                  return AnimatedDefaultTextStyle(
                                    style: TextStyle(
                                      // Replaces the theme's style, font and
                                      // all.
                                      fontFamily: FontFamily.pretendard,
                                      color: selected
                                          ? context.colors.text
                                          : context.colors.muted,
                                      fontSize: selected ? 16 : 14,
                                      fontWeight: FontWeight.w600,
                                      height: 1.60,
                                    ),
                                    duration: Duration(milliseconds: 100),
                                    // On one line, however large.
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('$year년'),
                                    ),
                                  );
                                }),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 64),
                    Expanded(
                      child: SizedBox(
                        height: itemExtent * 3,
                        child: ScrollSnapList(
                          scrollDirection: Axis.vertical,
                          itemCount: 12,
                          initialIndex: controller.baseDate.month - 1,
                          itemSize: itemExtent,
                          onItemFocus: (index) {
                            controller.selectedMonth = index + 1;
                          },
                          itemBuilder: (context, i) {
                            return SizedBox(
                              height: itemExtent,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Obx(() {
                                  bool selected =
                                      controller.selectedMonth == i + 1;
                                  return AnimatedDefaultTextStyle(
                                    style: TextStyle(
                                      fontFamily: FontFamily.pretendard,
                                      color: selected
                                          ? context.colors.text
                                          : context.colors.muted,
                                      fontSize: selected ? 16 : 14,
                                      fontWeight: FontWeight.w600,
                                      height: 1.60,
                                    ),
                                    duration: Duration(milliseconds: 100),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('${i + 1}월'),
                                    ),
                                  );
                                }),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                Align(
                  alignment: Alignment.center,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.colors.secondaryText.withAlpha(37),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      width: double.infinity,
                      height: itemExtent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 30),
          AppNormalButton(text: '이동', onTap: controller.closeAndApply),
          SizedBox(height: 24),
        ],
      ),
    );
  }
}
