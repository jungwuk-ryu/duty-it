import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_compare.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_day_card.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_sign_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_signs.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_words.dart';
import 'package:duty_it/app/modules/duty/widgets/import/kept_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/month_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The months as they will be, with what is not clear settled by a tap.
class ImportCheck extends StatefulWidget {
  const ImportCheck({super.key, required this.controller});

  final DutyImportController controller;

  @override
  State<ImportCheck> createState() => _ImportCheckState();
}

class _ImportCheckState extends State<ImportCheck> {
  final _scroll = ScrollController();
  final _grid = GlobalKey();

  /// Whether each day has what is on the picture over what was read from it, in
  /// place of the calendar as it will be.
  bool _compares = true;

  /// Whether another month can be chosen.
  bool _choosesMonth = false;

  DutyImportController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the week of the day that is being looked at into sight.
  void _bringUp(Duration duration) {
    final day = _controller.openDay.value;
    final month = _controller.month?.month;
    if (day == null || month == null) return;
    final grid = _grid.currentContext?.findRenderObject();
    if (grid is! RenderBox || !grid.hasSize) return;
    final week = (month.weekday % 7 + day - 1) ~/ 7;
    final height = grid.size.height / dutyWeeksOf(month).length;
    grid.showOnScreen(
      rect: Rect.fromLTWH(0, week * height, grid.size.width, height)
          // Along with the weeks around it.
          .inflate(height * .6),
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  }

  void _show(ImportMonth month) {
    HapticFeedback.selectionClick();
    setState(() => _choosesMonth = false);
    _controller.show(month);
  }

  void _askForMonth(ImportMonth month) {
    if (month != _controller.month) _show(month);
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        // Jumping would need a duration above none.
        duration:
            DuoMotion.durationOf(context) + const Duration(milliseconds: 1),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final import = _controller.import;
    final month = _controller.month;
    final day = _controller.openDay.value;
    // On its way out there is nothing left to show.
    if (import == null || month == null) return const SizedBox.expand();
    final roster = _controller.roster;
    final duties = _controller.duties;
    final open = _controller.openDaysOf(month);
    final change = import.differenceFrom(roster, month);
    final origin = import.source.origin;
    final compares = _compares && month.reading != null;
    final preview = DutyPreview(
      openDays: {for (final day in open) month.dateOf(day)},
      before: {
        if (!month.keepsRoster)
          for (final day in change.changed)
            month.dateOf(day): ?roster.typeOn(month.dateOf(day)),
      },
    );
    void onDay(int day) {
      HapticFeedback.selectionClick();
      _controller.toggleDay(day);
    }

    final above = [
      if (import.months.length > 1)
        _Months(controller: _controller, import: import, onShow: _show),
      if (month.isMonthSure)
        MonthHead(
          month: month.month,
          choices: month.picture == null ? null : _choices(import, month),
          isOpen: _choosesMonth,
          onOpen: () => setState(() => _choosesMonth = !_choosesMonth),
          other: month.picture == null
              ? null
              : _compares
              ? '달력 보기'
              : '$origin${KoreanParticle.and(origin)} 비교하기',
          onOther: () => setState(() => _compares = !_compares),
        )
      else
        MonthQuestion(
          question: import.source == ImportSource.photo
              ? '사진에서 몇 월인지 못 읽었어요. 맞는 달을 골라주세요'
              : '그림에 몇 월인지 안 적혀 있어요. 맞는 달을 골라주세요',
          choices: _choices(import, month),
        ),
      Column(
        children: [
          const DutyWeekdays(),
          if (compares)
            ImportCompare(
              key: _grid,
              controller: _controller,
              import: import,
              month: month,
              preview: preview,
              selectedDay: day,
              onDay: onDay,
            )
          else
            DutyMonthGrid(
              key: _grid,
              month: month.month,
              metrics: DutyGridMetrics.dutiesOnly(context, month.month),
              roster: _after(roster, duties),
              today: _controller.today,
              chips: const [],
              entriesOn: (_) => const [],
              onDay: (date) {
                if (!DateUtils.isSameMonth(date, month.month)) return;
                onDay(date.day);
              },
              selectedDay: day == null ? null : month.dateOf(day),
              preview: preview,
            ),
        ],
      ),
    ];
    return KeptInSight(
      what: _controller.openDay,
      bringUp: _bringUp,
      child: QuestionPage(
        title: '이렇게 옮길게요',
        question: '이렇게 옮길게요',
        note: compares
            ? '위가 $origin, 아래가 읽은 결과예요. 다르면 눌러서 바꿔요'
            : '칸을 누르면 바꿀 수 있어요',
        sectionGap: 16,
        controller: _scroll,
        sections: [
          ...above,
          if (month.isMonthSure && !month.isOnItsDays)
            RecordNote(
              '$origin${KoreanParticle.and(origin)} 요일이 달라요. '
              '맞는 달인지 확인해 주세요',
              top: 0,
            ),
          if (month.hiddenDays case final hidden
              when hidden.isNotEmpty && month.isMonthSure)
            RecordNote(
              '사진에 안 나온 '
              '${DutyWords.dayList(hidden.map(month.dateOf))}은 '
              '그대로 둬요. 칸을 눌러 채워도 돼요.',
              top: 0,
            ),
          if (import.canFillRest(month))
            SettingsCard(
              child: SettingsToggleTile(
                icon: Icons.weekend_rounded,
                title: import.source == ImportSource.phone
                    ? '적지 않은 ${import.bareDays(month).length}일은 오프로 채우기'
                    : '표시 없는 ${import.bareDays(month).length}일은 오프로 채우기',
                subtitle: switch (import.source) {
                  ImportSource.captures => '쉬는 날을 비워 두는 달력이라면 켜 주세요',
                  ImportSource.photo => '쉬는 날을 비워 두는 근무표라면 켜 주세요',
                  ImportSource.phone => '쉬는 날은 따로 적지 않았다면 켜 주세요',
                },
                checked: import.fillsRest(month),
                onToggle: () async =>
                    _controller.fillRest(fills: !import.fillsRest(month)),
              ),
            ),
          if (change.changed.isNotEmpty)
            _Difference(
              count: change.changed.length,
              source: import.source.origin,
              keepsRoster: month.keepsRoster,
              onChanged: (keeps) => _controller.keepRoster(keeps: keeps),
            )
          else if (change.known > 2 && change.added.isEmpty && open.isEmpty)
            _Same('${month.month.month}월은 지금 근무표와 같아서 그대로 둬요'),
          ImportSigns(
            signs: import.signs,
            title: import.source == ImportSource.phone ? '찾은 제목' : '알아본 표시',
            pieceOf: (sign, size) => ImportSignPiece(
              controller: _controller,
              sign: sign,
              size: size,
            ),
            types: roster.usable,
            used: _controller.usedTypeIds,
            onAnswer: _controller.answer,
          ),
          ?_leftOut(import),
        ],
        outcome: AppAnimatedSize(
          alignment: Alignment.bottomCenter,
          child: day != null
              ? ImportDayCard(
                  key: ValueKey(month.dateOf(day)),
                  controller: _controller,
                  import: import,
                  month: month,
                  day: day,
                )
              : _controller.openCount > 0
              ? _Note(
                  '확인할 칸 ${_controller.openCount}개는 그대로 둘게요. '
                  '나중에 채워도 돼요',
                )
              : const SizedBox(width: double.infinity),
        ),
        // Beside the days it is about.
        outcomeAt: above.length,
        isOutcomeAsking: day != null,
        button: _button(import, duties),
        onBack: _controller.back,
      ),
    );
  });

  Widget _button(DutyImport import, Map<DateTime, String> duties) {
    if (_controller.undecidedMonth case final month?) {
      return AppNormalButton(
        text: '몇 월인지 알려주세요',
        onTap: () => _askForMonth(month),
      );
    }
    if (duties.isEmpty && _controller.openCount > 0) {
      return AppNormalButton(
        text: '확인할 칸을 채워주세요',
        enabled: false,
        onTap: () {},
      );
    }
    final months = {for (final day in duties.keys) (day.year, day.month)};
    final hasDuties = import.months.any(
      (month) => _controller.roster.hasMonth(month.month),
    );
    return AppNormalButton(
      text: switch (months.length) {
        0 => hasDuties ? '이미 다 들어 있어요, 닫기' : '옮길 근무가 없어요, 닫기',
        1 => '${duties.length}칸 옮기기',
        final months => '$months달 ${duties.length}칸 옮기기',
      },
      onTap: _controller.bringIn,
    );
  }

  /// The roster once everything is in it.
  static DutyRoster _after(DutyRoster roster, Map<DateTime, String> duties) =>
      DutyRoster(
        types: roster.types,
        days: {
          ...roster.days,
          for (final MapEntry(key: day, value: typeId) in duties.entries)
            day: DutyDay(
              typeId: typeId,
              wishedOff: roster.dayOf(day).wishedOff,
            ),
        },
      );

  Widget _choices(DutyImport import, ImportMonth month) => MonthChoices(
    import.choicesFor(month),
    chosen: month.isMonthSure ? month.month : null,
    onChosen: (choice) {
      _controller.decideMonth(choice);
      setState(() => _choosesMonth = false);
    },
    today: _controller.today,
    canChoose: (to) => import.isFreeFor(month, to),
  );

  static Widget? _leftOut(DutyImport import) {
    final lines = [
      if (import.unreadable > 0) '달력을 못 찾은 그림 ${import.unreadable}장은 뺐어요',
      if (import.blanks > 0) '근무 표시가 없는 그림 ${import.blanks}장은 뺐어요',
      if (import.doubles > 0) '같은 달이 여러 장이면 더 잘 보이는 그림만 썼어요',
    ];
    return lines.isEmpty ? null : _Note(lines.join('\n'));
  }
}

/// The months of the pictures, each with how many days of it are left to look
/// at.
class _Months extends StatelessWidget {
  const _Months({
    required this.controller,
    required this.import,
    required this.onShow,
  });

  final DutyImportController controller;
  final DutyImport import;
  final ValueChanged<ImportMonth> onShow;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final year = controller.today.year;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        spacing: 7,
        children: [
          for (final month in import.months)
            Builder(
              builder: (context) {
                final open = controller.openDaysOf(month).length;
                final needsLook = !month.isMonthSure || open > 0;
                return MergeSemantics(
                  child: CategoryTag(
                    name: !month.isMonthSure
                        ? '몇 월?'
                        : month.month.year == year
                        ? '${month.month.month}월'
                        : '${month.month.year % 100}년 ${month.month.month}월',
                    isSelected: month == controller.month,
                    onTap: () => onShow(month),
                    leading: needsLook
                        ? month.isMonthSure
                              ? LookBadge('$open', label: '$open칸 확인 필요')
                              : const LookBadge('?', label: '달 확인 필요')
                        : Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: duty.ok,
                            semanticLabel: '확인 끝',
                          ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Marks what somebody should look at, or how much of that there is.
class LookBadge extends StatelessWidget {
  const LookBadge(this.text, {super.key, required this.label});

  final String text;

  /// What a screen reader says.
  final String label;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: duty.warn,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          text,
          semanticsLabel: label,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: duty.warnInk,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// Which month was read, with another way to look at it, and others it may be.
class MonthHead extends StatelessWidget {
  const MonthHead({
    super.key,
    required this.month,
    this.choices,
    required this.isOpen,
    required this.onOpen,
    this.other,
    required this.onOther,
  });

  final DateTime month;

  /// The months to choose from. Null where it can be no other.
  final Widget? choices;

  /// Whether they are in sight.
  final bool isOpen;
  final VoidCallback onOpen;

  /// What there is to look at instead.
  final String? other;
  final VoidCallback onOther;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${month.year}년 ${month.month}월',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -.4,
                height: 1.4,
              ),
            ),
          ),
          Wrap(
            children: [
              if (choices != null)
                _HeadButton(label: '다른 달이에요', isOpen: isOpen, onTap: onOpen),
              if (other case final other?)
                _HeadButton(label: other, onTap: onOther),
            ],
          ),
        ],
      ),
      AppAnimatedSize(
        child: !isOpen || choices == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: choices,
              ),
      ),
    ],
  );
}

class _HeadButton extends StatelessWidget {
  const _HeadButton({required this.label, required this.onTap, this.isOpen});

  final String label;
  final VoidCallback onTap;

  /// Whether what it opens is open, for one that does.
  final bool? isOpen;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: isOpen,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Text(
          label,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
      ),
    ),
  );
}

/// The months a picture may be of, and a way to any other.
class MonthChoices extends StatelessWidget {
  const MonthChoices(
    this.months, {
    super.key,
    required this.chosen,
    required this.onChosen,
    required this.today,
    this.canChoose,
    this.reach,
  });

  /// The likeliest ones.
  final List<DateTime> months;

  /// Null as long as nobody knows.
  final DateTime? chosen;
  final ValueChanged<DateTime> onChosen;
  final DateTime today;

  /// Whether a month is to be had at all.
  final bool Function(DateTime month)? canChoose;

  /// How many months it may be away from this one. Of old duties there is no
  /// telling how old they are.
  final int? reach;
  static const _longAgo = 20 * 12;
  static const _ahead = 12;

  Future<void> _chooseAny(BuildContext context) async {
    DateTime away(int months) => DateTime.utc(today.year, today.month + months);
    final month = await MonthPickSheet.show(
      context,
      MonthPickSheet(
        title: '몇 월 근무표인가요?',
        first: away(-(reach ?? _longAgo)),
        last: away(reach ?? _ahead),
        selected: chosen,
        shown: months.firstOrNull,
        canPick: canChoose,
      ),
    );
    if (month != null && context.mounted) onChosen(month);
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 7,
    runSpacing: 7,
    children: [
      for (final month in months)
        DutyChoice(
          label: '${month.year}년 ${month.month}월',
          isSelected: month == chosen,
          onTap: () {
            HapticFeedback.selectionClick();
            onChosen(month);
          },
        ),
      DutyChoice(label: '직접 고르기', onTap: () => unawaited(_chooseAny(context))),
    ],
  );
}

/// For a picture that does not say which month it is.
class MonthQuestion extends StatelessWidget {
  const MonthQuestion({
    super.key,
    required this.question,
    required this.choices,
  });

  final String question;
  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: duty.warnSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              AppUtils.keepWords(question),
              semanticsLabel: question,
              style: TextStyle(
                color: duty.warnSurfaceInk,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
          ),
          choices,
        ],
      ),
    );
  }
}

/// Which one goes, where the roster has other duties already.
class _Difference extends StatelessWidget {
  const _Difference({
    required this.count,
    required this.source,
    required this.keepsRoster,
    required this.onChanged,
  });

  final int count;

  /// Where the other duties are from.
  final String source;
  final bool keepsRoster;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.colors.subtleSurface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          '지금 근무표와 $count일 달라요',
          style: TextStyle(
            color: context.colors.text,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -.2,
            height: 1.4,
          ),
        ),
        AppSegmentedControl<bool>(
          segments: [
            AppSegment(value: false, label: '$source대로 바꾸기'),
            const AppSegment(value: true, label: '지금 그대로 두기'),
          ],
          selected: keepsRoster,
          onSelected: onChanged,
        ),
      ],
    ),
  );
}

/// A month there is nothing to do for.
class _Same extends StatelessWidget {
  const _Same(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
      decoration: BoxDecoration(
        color: duty.okSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        spacing: 9,
        children: [
          Icon(Icons.check_circle_rounded, size: 20, color: duty.ok),
          Expanded(
            child: Text(
              AppUtils.keepWords(text),
              semanticsLabel: text,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    style: TextStyle(
      color: context.colors.secondaryText,
      fontSize: 13.5,
      height: 1.5,
    ),
  );
}
