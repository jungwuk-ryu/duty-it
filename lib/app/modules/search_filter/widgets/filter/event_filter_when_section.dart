import 'package:duty_it/app/core/models/day_span.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/date_range_filter_fields.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/joined_cells.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// When it is held: the months ahead to fill in, which run together into one
/// period, and below them its first and last day.
class EventFilterWhenSection extends GetView<SearchFilterViewController> {
  const EventFilterWhenSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final period = controller.draft.eventPeriod;
    final months = controller.months;
    return FilterSection(
      title: '행사 기간',
      note: period.isAnyDay ? '고르지 않으면 모두 볼게요' : '행사 날짜가 따로 없는 서포터즈·공모전 등은 빠져요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final inOneRow =
                  constraints.maxWidth >=
                  JoinedCells.widthFor(
                    context,
                    columns: months.length,
                    ems: 2.4,
                  );
              final columns = inOneRow ? months.length : months.length ~/ 2;
              return JoinedCells<DateTime>(
                // The months go on from the end of a row to the next, not
                // down.
                apartRows: inOneRow ? const {} : const {1},
                cells: [
                  for (final (index, month) in months.indexed)
                    JoinedCell(
                      value: month,
                      label: '${month.month}월',
                      spoken: '${month.year}년 ${month.month}월',
                      column: index % columns,
                      row: index ~/ columns,
                    ),
                ],
                picked: period.covered(months),
                onTap: controller.toggleMonth,
              );
            },
          ),
          DateRangeFilterFields(
            label: '행사 기간',
            from: period.from,
            to: period.to,
            onFromChanged: (day) => controller.eventDateFrom = day,
            onToChanged: (day) => controller.eventDateTo = day,
          ),
        ],
      ),
    );
  });
}
