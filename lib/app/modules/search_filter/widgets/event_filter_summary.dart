import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Keep applied event conditions visible and individually removable on lists.
class EventFilterSummary extends StatelessWidget {
  const EventFilterSummary({super.key});

  String _period(String label, DateTime? from, DateTime? to) {
    String date(DateTime value) =>
        AppUtils.formatIsoDate(value).replaceAll('-', '.');
    if (from == null) return '$label ${date(to!)}까지';
    if (to == null) return '$label ${date(from)}부터';
    if (AppUtils.isSameDay(from, to)) return '$label ${date(from)}';
    return '$label ${date(from)}–${date(to)}';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<SearchFilterService>();
    final filter = service.filter;
    final chips = <Widget>[];
    void chip(
      String label,
      String removeLabel,
      VoidCallback onRemove, {
      Widget? avatar,
    }) {
      chips.add(
        InputChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          tooltip: label,
          avatar: avatar,
          deleteButtonTooltipMessage: removeLabel,
          onDeleted: onRemove,
        ),
      );
    }

    final host = filter.host;
    if (host != null) {
      chip(
        host.name,
        '주최 필터 해제',
        () => service.updateFilter(filter.copyWith(host: null)),
        avatar: const Icon(Icons.business_outlined, size: 18),
      );
    }
    if (filter.onlyRecruiting) {
      chip(
        '신청 가능',
        '신청 가능 필터 해제',
        () => service.updateFilter(
          filter.copyWith(recruitment: RecruitmentFilter.all),
        ),
      );
    }
    if (filter.eventDateFrom != null || filter.eventDateTo != null) {
      chip(
        _period('행사', filter.eventDateFrom, filter.eventDateTo),
        '행사 기간 필터 해제',
        () => service.updateFilter(
          filter.copyWith(eventDateFrom: null, eventDateTo: null),
        ),
      );
    }
    if (filter.recruitment == RecruitmentFilter.dateRange &&
        (filter.recruitmentDateFrom != null ||
            filter.recruitmentDateTo != null)) {
      chip(
        _period('모집', filter.recruitmentDateFrom, filter.recruitmentDateTo),
        '모집 기간 필터 해제',
        () => service.updateFilter(
          filter.copyWith(
            recruitment: RecruitmentFilter.all,
            recruitmentDateFrom: null,
            recruitmentDateTo: null,
          ),
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 8, runSpacing: 4, children: chips),
      ),
    );
  });
}
