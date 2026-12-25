import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_subtitle.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/modules/search_filter/widgets/sections/search_filter_section.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/widgets.dart';

import 'package:get/get.dart';

class SearchFilterCategorySection extends SearchFilterSection {
  const SearchFilterCategorySection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SearchFilterSectionTitle("카테고리"),
            SizedBox(width: 8),
            SearchFilterSectionSubtitle('중복 선택 가능'),
          ],
        ),
        // One Obx: the server's list can gain or lose types while it is open.
        Obx(
          () => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              IntrinsicWidth(
                child: CategoryTag(
                  name: '전체',
                  isSelected: !controller.hasSelectedTypes(),
                  onTap: controller.clearSelectedTypes,
                ),
              ),
              for (final type in controller.eventTypes)
                IntrinsicWidth(
                  key: ValueKey(type.code),
                  child: CategoryTag(
                    name: type.name,
                    isSelected: controller.isTypeSelected(type.code),
                    onTap: () => controller.toggleType(type.code),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
