import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_item_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/duty/widgets/check_row.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Whether to count down to a day, in its sheet.
class DayCountRow extends StatefulWidget {
  const DayCountRow({super.key, required this.day});

  final DateTime day;

  @override
  State<DayCountRow> createState() => _DayCountRowState();
}

class _DayCountRowState extends State<DayCountRow> {
  final _months = MonthsInUse();

  @override
  void dispose() {
    _months.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(() {
      final day = widget.day;
      final isCounted = decor.dDay?.date == day;
      if (!decor.isOffered || !isCounted && !day.isAfter(decor.today)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: CheckRow(
          icon: isCounted ? Icons.flag_rounded : Icons.flag_outlined,
          title: '디데이로 세기',
          note:
              '${isCounted ? '달력 아래에 보여요 · ' : ''}'
              '${decor.countOf(DDay(date: day), months: _months).summary}',
          isOn: isCounted,
          onTap: () => isCounted
              ? decor.stopCounting()
              : decor.pickDDay(day, months: _months),
        ),
      );
    });
  }
}

/// At the foot of a day's sheet: a few items that go with it.
class DayDecorSection extends StatefulWidget {
  const DayDecorSection({super.key, required this.day});

  final DateTime day;

  @override
  State<DayDecorSection> createState() => _DayDecorSectionState();
}

class _DayDecorSectionState extends State<DayDecorSection> {
  final _months = MonthsInUse();

  @override
  void dispose() {
    _months.close();
    super.dispose();
  }

  /// Goes on with everything else there is to decorate the day with.
  void _decorate(DecorController decor) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    final tabs = Get.find<MainViewController>();
    if (tabs.pageIndex.value != MainViewController.dutyCalendar) {
      tabs.changeTab(MainViewController.calendar);
    }
    decor.start(day: widget.day);
  }

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(() {
      if (!decor.isOffered) return const SizedBox.shrink();
      final day = widget.day;
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: _Items(
          decor,
          day: day,
          pose: decor.poseOn(day, months: _months),
          ideas: decor.ideasFrom(_months).on(day),
          onMore: () => _decorate(decor),
        ),
      );
    });
  }
}

/// Three to put there at once, and the way to all of them.
class _Items extends StatelessWidget {
  const _Items(
    this.decor, {
    required this.day,
    required this.pose,
    required this.ideas,
    required this.onMore,
  });

  static const _offered = 3;

  final DecorController decor;
  final DateTime day;
  final ItemPose pose;
  final List<DecorIdea> ideas;
  final VoidCallback onMore;

  /// What is made from here is made for this day.
  Future<void> _make() async {
    final id = await makeOwnItem();
    final item = decor.decor.own[id];
    if (item != null && decor.itemOn(day) != item) decor.putItem(item, on: day);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final chosen = decor.itemOn(day);
    final offered = DecorIdeas.offered(ideas).take(_offered).toList();
    final newest = decor.decor.own.values
        .where((item) => item.picture != null)
        .firstOrNull;
    // What stands there takes the last place, so that nothing else moves, or
    // else what somebody made last.
    if (chosen != null && !offered.contains(chosen)) {
      offered.last = chosen;
    } else if (newest != null && chosen != offered.last) {
      offered.last = newest;
    }
    final why = switch (DecorIdeas.reasonsOf(ideas)) {
      final reasons? => '이날에 맞춰 골랐어요: $reasons',
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '스티커',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: onMore,
              icon: const DecorIcon(DecorSign.item, size: 18),
              label: const Text('더 꾸미기'),
              style: TextButton.styleFrom(
                foregroundColor: colors.text,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  // A button's own style replaces the theme's font.
                  fontFamily: FontFamily.pretendard,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (decor.offersOwnItems) MakeItemCell(onTap: _make),
            for (final item in offered)
              ItemCell(
                item,
                pose: pose,
                isOn: item == chosen,
                onTap: () => decor.putItem(item, on: day),
              ),
          ],
        ),
        if (why != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              AppUtils.keepWords(why),
              semanticsLabel: why,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
            ),
          ),
      ],
    );
  }
}
