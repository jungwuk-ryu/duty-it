import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/d_day_choices.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/ask_for_day.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/patient_notice.dart';
import 'package:duty_it/app/widgets/sheet_group.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// All that can be changed about the day somebody counts down to, under the
/// card as it is going to look.
class DDaySheet extends StatefulWidget {
  const DDaySheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show<void>(context, (_) => const DDaySheet());

  @override
  State<DDaySheet> createState() => _DDaySheetState();
}

class _DDaySheetState extends State<DDaySheet> {
  final DecorController _decor = Get.find();
  final _photo = DDayPhotoController.instance;
  final _months = MonthsInUse();

  static const _margin = SheetGroup.margin;

  /// How far ahead a day can be.
  static const _years = 5;

  @override
  void dispose() {
    _months.close();
    // What came of the last photo is not to stand here another time.
    _photo.forget();
    super.dispose();
  }

  Future<void> _askForDay(DateTime current) async {
    final today = _decor.today;
    final day = await askForDay(
      context,
      title: '디데이 날짜',
      current: current,
      first: today,
      last: DateTime.utc(today.year + _years, 12, 31),
    );
    if (day != null) _decor.pickDDay(day, months: _months);
  }

  void _stop() {
    Navigator.of(context).pop();
    _decor.stopCounting();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final dDay = _decor.dDay;
    final tags = dDayTags(_decor, months: _months);
    return ConditionSheet(
      title: '디데이',
      reachesEdges: true,
      onApply: () => Navigator.of(context).pop(),
      applyLabel: '완료',
      children: [
        if (dDay != null) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(_margin, 4, _margin, 0),
            child: DDayCard.preview(),
          ),
          SheetGroup(
            title: '날짜',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _margin),
                  child: _DayField(
                    dDay.date,
                    onTap: () => unawaited(_askForDay(dDay.date)),
                  ),
                ),
                if (tags.isNotEmpty)
                  ChoiceRow(label: '다가오는 날', margin: _margin, children: tags),
              ],
            ),
          ),
          SheetGroup(
            title: '이름',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _margin),
              child: DDayNameField(_decor, dDay),
            ),
          ),
          PatientNotice(
            dDay.name,
            onCover: _decor.nameDDay,
            margin: const EdgeInsets.fromLTRB(_margin, 6, _margin, 0),
          ),
          SheetGroup(
            title: '꾸미기',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                DDayPictureLine(_decor, dDay, margin: _margin),
                DDayItems(_decor, dDay, margin: _margin),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (HomeWidgetService.current?.isAvailable ?? false)
                _action('위젯으로 꺼내기', _showWidget),
              _action('디데이 그만 세기', _stop),
            ],
          ),
        ],
      ],
    );
  });

  void _showWidget() => unawaited(
    HomeWidgetOfferSheet.add(const HomeWidgetOffer(HomeWidgetKind.dDay)),
  );

  Widget _action(String label, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.secondaryText,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(label),
  );
}

/// The day as it is, which opens a calendar.
class _DayField extends StatelessWidget {
  const _DayField(this.day, {required this.onTap});

  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      child: Material(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DutyWords.dateWithWeekday(day),
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.5,
                    ),
                  ),
                ),
                Icon(
                  Icons.calendar_today_outlined,
                  size: 18,
                  color: colors.secondaryText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
