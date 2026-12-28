import 'dart:async';

import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/candidacy_standing.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_track.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The jobs somebody applies for, what comes first on top. There is nothing to
/// see without any.
class CandidacySection extends StatefulWidget {
  const CandidacySection({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final EdgeInsets margin;

  /// How many are told of in full before the rest is asked for.
  static const shown = 3;

  @override
  State<CandidacySection> createState() => _CandidacySectionState();
}

class _CandidacySectionState extends State<CandidacySection> {
  bool _isWhole = false;

  @override
  Widget build(BuildContext context) {
    final book = CandidacyBook.current;
    if (book == null) return const SizedBox.shrink();
    return DutyClock(
      builder: (context, now) => Obx(() {
        final today = AppUtils.calendarDay(now);
        final standings = book.standingsOn(today);
        if (standings.isEmpty) return const SizedBox.shrink();
        // One left over is told of as well: a button takes as much room.
        final isWhole =
            _isWhole || standings.length <= CandidacySection.shown + 1;
        final shown = isWhole
            ? standings
            : standings.take(CandidacySection.shown).toList();
        final names = [
          for (final standing in standings)
            book.nameOf(standing.candidacy.postingId),
        ];
        final clashes = InterviewClash.among(
          book.candidacies.value.values,
          today: today,
        );
        return DutyCardFrame(
          margin: widget.margin,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Heading(count: standings.length),
              for (final (index, standing) in shown.indexed) ...[
                if (index > 0)
                  Divider(
                    height: 29,
                    thickness: 1,
                    color: context.colors.border.withValues(alpha: .7),
                  )
                else
                  const SizedBox(height: 10),
                _Place(
                  standing,
                  key: ValueKey(standing.candidacy.postingId),
                  name: names[index],
                  // Two postings of one place are told apart by their titles.
                  title: names.where((name) => name == names[index]).length > 1
                      ? book.titleOf(standing.candidacy.postingId)
                      : null,
                ),
              ],
              if (!isWhole)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: _WideButton(
                    label: '${standings.length - shown.length}곳 더 보기',
                    onTap: () => setState(() => _isWhole = true),
                  ),
                ),
              for (final clash in clashes)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: _ClashNote(clash, book: book),
                ),
            ],
          ),
        );
      }),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              '지원 일정',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
          ),
          Text(
            '$count곳',
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
  );
}

/// One place: who it is, what comes next, and the way there.
class _Place extends StatelessWidget {
  const _Place(this.standing, {super.key, required this.name, this.title});

  final CandidacyStanding standing;
  final String name;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final id = standing.candidacy.postingId;
    final hasApplied = standing.candidacy.hasApplied;
    void open() => unawaited(CandidacySheet.show(context, id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.3,
                            height: 1.4,
                          ),
                        ),
                        Text(
                          standing.words,
                          style: TextStyle(
                            color: standing.daysLeft == null
                                ? colors.muted
                                : hasApplied
                                ? colors.violet
                                : colors.accent,
                            fontSize: 15,
                            fontWeight: standing.daysLeft == null
                                ? FontWeight.w600
                                : FontWeight.w800,
                            letterSpacing: -.3,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                    if (title case final title?)
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    const SizedBox(height: 12),
                    CandidacyTrack(standing),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!hasApplied)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _WideButton(
              label: '지원했어요',
              spoken: '$name 지원했어요',
              onTap: () => unawaited(CandidacyActions.markApplied(id)),
            ),
          ),
      ],
    );
  }
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.label, required this.onTap, this.spoken});

  final String label;
  final String? spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: colors.text,
        backgroundColor: colors.surface,
        side: BorderSide(color: colors.border),
        minimumSize: const Size.fromHeight(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, semanticsLabel: spoken),
    );
  }
}

/// That interviews of several places fall on the same day, and who could give
/// them another.
class _ClashNote extends StatelessWidget {
  const _ClashNote(this.clash, {required this.book});

  final InterviewClash clash;
  final CandidacyBook book;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    // Where a place takes several days, theirs may be another one.
    final isSure = clash.postings.every(
      (id) =>
          book
              .candidacies
              .value[id]
              ?.schedule[SelectionStep.interview]
              ?.isOneDay ??
          true,
    );
    final days = DutyWords.span(
      clash.days.first,
      clash.days.last,
      withMonth: true,
    );
    final title = '$days 면접이 ${isSure ? '겹쳐요' : '겹칠 수 있어요'}';
    final note = switch (clash.wayOut) {
      (:final posting, :final day) => () {
        final name = book.nameOf(posting);
        return '$name${KoreanParticle.topic(name)} '
            '${day.month == clash.days.first.month ? '${day.day}일' : DutyWords.date(day)}'
            '에도 면접이 있어요';
      }(),
      null => clash.postings.map(book.nameOf).join(', '),
    };
    Text text(String words, double size, FontWeight weight) => Text(
      AppUtils.keepWords(words),
      semanticsLabel: words,
      style: TextStyle(
        color: duty.warnSurfaceInk,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: -.2,
        height: 1.45,
      ),
    );
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 12),
        decoration: BoxDecoration(
          color: duty.warnSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.bolt_rounded,
                size: 19,
                color: duty.warnSurfaceInk,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text(title, 15, FontWeight.w700),
                  text(note, 13, FontWeight.w500),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
