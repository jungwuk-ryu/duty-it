import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward_draft.dart';
import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_check.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_choices.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_day_card.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_signs.dart';
import 'package:duty_it/app/modules/duty/widgets/import/kept_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/roster_table.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/upload/upload_signs.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The month as the ward will see it, with what is not clear settled by a tap.
class UploadCheck extends StatefulWidget {
  const UploadCheck({super.key, required this.controller});

  final WardUploadController controller;

  @override
  State<UploadCheck> createState() => _UploadCheckState();
}

class _UploadCheckState extends State<UploadCheck> {
  final _scroll = ScrollController();
  final _table = GlobalKey<RosterTableState>();

  /// Whether the photo is shown in place of the table read from it.
  bool _showsPhoto = false;

  /// Whether another month can be chosen.
  bool _choosesMonth = false;

  WardUploadController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _bringUp(Duration duration) {
    final cell = _controller.openCell.value;
    if (cell == null) return;
    final place = _controller.draft!.people.indexOf(cell.row);
    if (place < 0) return;
    _table.currentState?.bringUp(place, cell.day, duration: duration);
  }

  void _askForMonth() {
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
    final draft = _controller.draft!;
    final roster = _controller.roster;
    final cell = _controller.openCell.value;
    final open = draft.open;
    final month = draft.month;
    // The likeliest one, as long as nobody said which it is.
    final shown = month ?? draft.months.first;
    final choices = MonthChoices(
      [?month, ...draft.months.where((other) => other != month).take(4)],
      chosen: month,
      onChosen: (month) {
        _controller.decideMonth(month);
        setState(() => _choosesMonth = false);
      },
      today: _controller.today,
      reach: WardDraft.reach,
    );
    final above = [
      if (month == null)
        MonthQuestion(
          question: '사진에서 몇 월인지 못 읽었어요. 맞는 달을 골라주세요',
          choices: choices,
        )
      else ...[
        MonthHead(
          month: month,
          choices: choices,
          isOpen: _choosesMonth,
          onOpen: () => setState(() => _choosesMonth = !_choosesMonth),
          other: _showsPhoto ? '표로 보기' : '사진 보기',
          onOther: () => setState(() => _showsPhoto = !_showsPhoto),
        ),
        ?_note(month),
      ],
      if (_showsPhoto && month != null)
        _Photo(_controller)
      else
        _tableOf(draft, roster, shown, open: open, picked: cell),
    ];
    final hidden = draft.hiddenDays;
    return KeptInSight(
      what: _controller.openCell,
      bringUp: _bringUp,
      child: QuestionPage(
        title: '이렇게 올릴게요',
        question: '이렇게 올릴게요',
        note: '칸을 누르면 바꿀 수 있어요',
        sectionGap: 16,
        controller: _scroll,
        sections: [
          ...above,
          if (hidden.isEmpty && draft.cutCells > 0)
            RecordNote(
              '사진에서 잘린 ${draft.cutCells}칸은 비워 둬요. 칸을 눌러 채워도 돼요.',
              top: 0,
            ),
          if (hidden.isNotEmpty)
            RecordNote(
              '사진에 안 나온 '
              '${DutyWords.dayList(hidden.map((day) => _dateOf(shown, day)))}은 '
              '비워 둬요. 칸을 눌러 채워도 돼요.',
              top: 0,
            ),
          if (draft.canFillRest)
            SettingsCard(
              child: SettingsToggleTile(
                icon: Icons.weekend_rounded,
                title: '표시 없는 ${draft.bareCells}칸은 오프로 채우기',
                subtitle: '쉬는 날을 비워 두는 근무표라면 켜 주세요',
                checked: draft.fillsRest,
                onToggle: () async =>
                    _controller.fillRest(fills: !draft.fillsRest),
              ),
            ),
          ImportSigns(
            signs: draft.signs,
            title: '알아본 표시',
            pieceOf: (sign, size) => SizedBox(
              width: size.width,
              child: Center(
                heightFactor: 1,
                child: RosterPiece(
                  _controller,
                  cell: sign.sample,
                  height: size.height,
                ),
              ),
            ),
            types: roster.usable,
            used: _controller.usedTypeIds,
            onAnswer: _controller.answer,
          ),
          const RecordNote(
            '올리면 병동 사람 모두에게 보이고, 들어온 사람은 달력도 채워져요. '
            '아직 안 들어온 사람은 이름을 가려서 보여줘요.',
            top: 0,
          ),
        ],
        outcome: AppAnimatedSize(
          alignment: Alignment.bottomCenter,
          child: cell != null
              ? _CellCard(
                  key: ValueKey(cell),
                  controller: _controller,
                  month: shown,
                  cell: cell,
                )
              : open.isNotEmpty
              ? RecordNote('확인할 칸 ${open.length}개는 비워 두고 올려요.', top: 0)
              : const SizedBox(width: double.infinity),
        ),
        // Beside the days it is about.
        outcomeAt: above.length,
        isOutcomeAsking: cell != null,
        button: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (_controller.failure.value case final failure?)
              ImportProblem(failure, icon: Icons.cloud_off_rounded),
            if (month == null)
              AppNormalButton(text: '몇 월인지 알려주세요', onTap: _askForMonth)
            else
              AppNormalButton(
                text: '${month.month}월 근무표 올리기',
                loading: _controller.isSending.value,
                onTap: () => unawaited(_controller.upload()),
              ),
          ],
        ),
        onBack: _controller.back,
      ),
    );
  });

  Widget _tableOf(
    WardDraft draft,
    DutyRoster roster,
    DateTime month, {
    required List<RosterCell> open,
    required RosterCell? picked,
  }) {
    final me = _controller.ward?.me.name;
    final people = draft.people;
    final asked = open.toSet();
    return RosterTable(
      key: _table,
      month: month,
      rows: people.length,
      today: _controller.today,
      // Each cell can be tapped.
      leastDay: 30,
      name: (index) {
        final name = draft.nameOf(people[index]);
        final left = open.where((cell) => cell.row == people[index]).length;
        return RosterName(
          name,
          isStrong: me != null && WardDraft.areSame(name, me),
          label: left == 0 ? name : '$name, 확인할 칸 $left개',
        );
      },
      cell: (index, day, size) {
        final cell = (row: people[index], day: day.day);
        return _Cell(
          roster.types[draft.dutyAt(cell)],
          size: size,
          isOpen: asked.contains(cell),
          isPicked: cell == picked,
        );
      },
      onCell: (index, day) {
        HapticFeedback.selectionClick();
        _controller.toggleCell((row: people[index], day: day));
      },
    );
  }

  /// What is worth knowing about [month] before everybody has it.
  Widget? _note(DateTime month) {
    final asked = _controller.visit.month;
    final isKnown = _controller.ward?.hasRosterOf(month) ?? false;
    final table = _controller.draft!.table;
    final lines = [
      if (month != asked && table.isMonthWritten && month == table.months.first)
        '사진은 ${asked.month}월이 아니라 ${month.month}월 근무표예요.',
      if (isKnown)
        '지금 올라와 있는 ${month.month}월 근무표를 이걸로 바꿔요. '
            '${_controller.draft!.hiddenDays.isEmpty ? '' : '사진에 안 나온 날은 비게 돼요. '}'
            '각자 직접 고친 날은 그대로 남아요.',
    ];
    return lines.isEmpty ? null : RecordNote(lines.join(' '), top: 0);
  }
}

/// The rows of the photo laid flat, to be pushed along as the table is.
class _Photo extends StatelessWidget {
  const _Photo(this.controller);

  final WardUploadController controller;

  static const _rowHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    final image = controller.picture;
    final table = controller.draft!.table;
    if (image == null) return const SizedBox.shrink();
    return Semantics(
      image: true,
      label: '사진 속 근무표',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: _rowHeight * table.rows.length,
            child: AspectRatio(
              aspectRatio: table.picture.width / table.picture.height,
              child: HeldImage(
                image: image,
                builder: (context, image) => RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A cell of the table, with a rim while it is looked at.
class _Cell extends StatelessWidget {
  const _Cell(
    this.type, {
    required this.size,
    required this.isOpen,
    required this.isPicked,
  });

  final DutyType? type;
  final Size size;

  /// Whether nobody could tell yet what is in it.
  final bool isOpen;
  final bool isPicked;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final height = size.height;
    final inner = height - 4;
    final radius = BorderRadius.circular(inner * .32);
    final cell = !isOpen
        ? StripDuty.cell(type, size)
        : Container(
            height: inner,
            margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
            decoration: BoxDecoration(
              color: duty.warnSurface,
              border: Border.all(color: duty.warn, width: 1.5),
              borderRadius: radius,
            ),
            child: Center(
              child: Text(
                '?',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: duty.warnSurfaceInk,
                  fontSize: inner * .48,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ),
          );
    if (!isPicked) return cell;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.text, width: 2.5),
        borderRadius: BorderRadius.circular(height * .34),
      ),
      child: cell,
    );
  }
}

/// A cell to settle: how it is on the photo, whose it is, and what it may be.
class _CellCard extends StatelessWidget {
  const _CellCard({
    super.key,
    required this.controller,
    required this.month,
    required this.cell,
  });

  final WardUploadController controller;
  final DateTime month;
  final RosterCell cell;

  WardDraft get _draft => controller.draft!;

  @override
  Widget build(BuildContext context) {
    final duty = _draft.dutyAt(cell);
    return DayToSettle(
      origin: _draft.isShown(cell)
          ? RosterPiece(controller, cell: cell)
          : const DutyTile(null, size: 48),
      title:
          '${_draft.nameOf(cell.row)}님 '
          '${DutyWords.dateWithWeekday(_dateOf(month, cell.day))}',
      reason: _reason,
      choices: ImportChoices(
        types: controller.roster.usable,
        used: controller.usedTypeIds,
        selected: duty,
        onSelected: controller.settle,
        noneLabel: '비워 두기',
        isNone: _draft.isCorrected(cell) && duty == null,
        word: _draft.signAt(cell)?.word,
      ),
    );
  }

  /// Why it is as it is.
  String get _reason {
    if (_draft.isCorrected(cell)) return '직접 골랐어요';
    if (!_draft.isShown(cell)) return '사진에 안 나온 날이에요';
    switch (_draft.doubtAt(cell)) {
      case CellDoubt.unclear:
        final guess = controller.roster.types[_draft.guessAt(cell)];
        return guess == null ? '이 칸은 잘 안 보여요' : '${guess.name}처럼 보이는데 확실하지 않아요';
      case CellDoubt.unknown:
        return '한 칸에만 있는 표시예요. 어떤 근무예요?';
      case CellDoubt.bare:
        return '이 칸만 표시가 안 보여요';
      case null:
    }
    final sign = _draft.signAt(cell);
    if (sign == null) {
      return _draft.fillsRest ? '표시가 없어서 오프로 채워요' : '표시가 없는 칸이에요';
    }
    return sign.answer == const SignAnswer.none() ? '근무가 아닌 표시예요' : '이렇게 읽었어요';
  }
}

DateTime _dateOf(DateTime month, int day) =>
    DateTime.utc(month.year, month.month, day);
