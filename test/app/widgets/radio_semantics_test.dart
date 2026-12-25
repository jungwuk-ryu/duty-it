import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const phones = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  /// iOS reads what is selected and Android what is checked. Android would
  /// say it twice if it were told both.
  Matcher isRadioButton({required bool isChosen}) {
    final isApple = defaultTargetPlatform == TargetPlatform.iOS;
    return isSemantics(
      isInMutuallyExclusiveGroup: true,
      hasCheckedState: true,
      isChecked: isChosen,
      hasSelectedState: isApple,
      isSelected: isApple && isChosen,
    );
  }

  testWidgets('a segmented control says which choice is picked', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppSegmentedControl<int>(
            segments: const [
              AppSegment(value: 0, label: '상관없음'),
              AppSegment(value: 1, label: '정규직'),
            ],
            selected: 1,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('정규직')),
      isRadioButton(isChosen: true),
    );
    expect(
      tester.getSemantics(find.text('상관없음')),
      isRadioButton(isChosen: false),
    );
  }, variant: phones);

  testWidgets('a sort menu says which order is picked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SortMenu(
            selected: EventSortingType.latest,
            options: EventSortingType.values,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('최신순'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('최신 등록순')),
      isRadioButton(isChosen: true),
    );
    expect(
      tester.getSemantics(find.text('모집 마감 임박순')),
      isRadioButton(isChosen: false),
    );
  }, variant: phones);
}
