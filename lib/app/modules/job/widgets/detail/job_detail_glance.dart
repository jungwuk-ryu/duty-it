import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_shift_timeline.dart';
import 'package:duty_it/app/widgets/skeleton_box.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';

/// The first questions about a job, answered in the same places for every
/// posting: what it pays, when one works, whom it takes, on what contract,
/// and where. Each leads to the part of the page that tells the rest.
class JobDetailGlance extends StatelessWidget {
  const JobDetailGlance({
    super.key,
    required this.job,
    required this.brief,
    required this.parts,
    required this.onOpen,
    this.isLoading = false,
    this.isComplete = true,
  });

  final JobPosting job;
  final JobBrief brief;

  /// Whether more of the posting is on its way.
  final bool isLoading;

  /// Whether this is all of the posting, so that a blank is the posting's.
  final bool isComplete;

  /// The parts the page has to lead to.
  final Set<JobDetailPart> parts;
  final ValueChanged<JobDetailPart> onOpen;

  @override
  Widget build(BuildContext context) {
    final hours = brief.hours;
    final week = hours == null || hours.isOnlyWeek ? null : hours.week;
    final contract = brief.contract;
    final career = brief.requirements.career;
    final place = job.locationText.trim();
    return JobGlanceGrid(
      pay: _Pay(brief: brief, blank: _blank),
      answers: [
        _answer(
          JobDetailPart.hours,
          icon: Icons.schedule_rounded,
          label: '근무',
          value: hours == null ? null : hours.summary ?? hours.text,
          note: week?.join(' · '),
          picture: hours == null || hours.shifts.isEmpty
              ? null
              : JobShiftStrip(shifts: hours.shifts),
          otherwise: hours?.otherwise,
        ),
        _answer(
          JobDetailPart.requirements,
          icon: Icons.badge_outlined,
          label: '경력',
          value: career?.label,
          note: _careerNote,
          otherwise: brief.requirements.careerOtherwise,
        ),
        _answer(
          JobDetailPart.terms,
          icon: Icons.assignment_outlined,
          label: '고용 형태',
          value: contract?.label,
          note: contract?.notes.join(' · '),
          otherwise: contract?.otherwise,
        ),
        _answer(
          JobDetailPart.place,
          icon: Icons.place_outlined,
          label: '근무지',
          value: place.isEmpty ? null : JobListSummary.location(place),
          note: _placeNote(JobDistance.label),
          spokenNote: _placeNote(JobDistance.spoken),
        ),
      ],
    );
  }

  Widget _answer(
    JobDetailPart part, {
    required IconData icon,
    required String label,
    required String? value,
    required String? note,
    String? spokenNote,
    Widget? picture,
    String? otherwise,
  }) => _Answer(
    icon: icon,
    label: label,
    value: value,
    note: note == null || note.isEmpty ? null : note,
    spokenNote: spokenNote,
    picture: picture,
    caution: otherwise == null ? null : JobText.inText(otherwise),
    blank: _blank,
    onTap: value != null && parts.contains(part) ? () => onOpen(part) : null,
  );

  _Blank get _blank => isLoading
      ? _Blank.loading
      : !isComplete
      ? _Blank.unknown
      : job.isWhole
      ? _Blank.missing
      : _Blank.elsewhere;

  String? get _careerNote {
    final JobRequirements(:career, :education) = brief.requirements;
    if (education != null && !education.endsWith('무관')) return education;
    if (career == null || brief.requirements.careerOtherwise != null) {
      return education;
    }
    if (career.isPreferred) return '필수는 아니에요';
    return career.kind == JobCareerKind.anyone ? '신입도 지원할 수 있어요' : education;
  }

  String? _placeNote(String Function(double km) name) {
    final distance = job.distanceKm;
    if (distance != null) return '내 위치에서 ${name(distance)}';
    final station = brief.station;
    return station == null ? null : [station.name, ?station.distance].join(' ');
  }
}

/// Lays out [pay] over a grid of [answers], or beside it where it is wide.
class JobGlanceGrid extends StatelessWidget {
  const JobGlanceGrid({super.key, required this.pay, required this.answers});

  /// The same grid while the posting is on its way.
  factory JobGlanceGrid.loading({Key? key}) => JobGlanceGrid(
    key: key,
    pay: const SkeletonBox(height: 122, radius: _radius),
    answers: List.filled(4, const SkeletonBox(height: 104, radius: _radius)),
  );

  final Widget pay;
  final List<Widget> answers;

  static const _radius = 18.0;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(14) / 14,
      );
      final width = constraints.maxWidth;
      final columns = width / scale < 270 ? 1 : 2;
      final grid = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < answers.length; i += columns) ...[
            if (i > 0) const SizedBox(height: _gap),
            if (columns == 1)
              answers[i]
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: answers[i]),
                    const SizedBox(width: _gap),
                    Expanded(child: answers[i + 1]),
                  ],
                ),
              ),
          ],
        ],
      );
      if (width / scale < 620) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pay,
            const SizedBox(height: _gap),
            grid,
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 4, child: pay),
            const SizedBox(width: _gap),
            Expanded(flex: 5, child: grid),
          ],
        ),
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tile = Material(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(JobGlanceGrid._radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: child,
        ),
      ),
    );
    return onTap == null ? tile : TapScale(child: tile);
  }
}

class _Pay extends StatelessWidget {
  const _Pay({required this.brief, required this.blank});

  final JobBrief brief;
  final _Blank blank;

  static final _digits = RegExp(r'[\d,.]+(?:~[\d,.]+)?');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pay = brief.pay;
    final words = brief.payText;
    final notes = [
      // The employer's own words tell these too.
      if (pay != null && pay.text == null) ...[
        if (pay.bonus case final bonus?) '상여금 $bonus 별도',
        if (pay.isNegotiable) '면접 후 달라질 수 있어요',
        if (pay.isBeforeTax) '세전',
      ],
    ];
    return MergeSemantics(
      child: _Tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Label(
              icon: Icons.payments_outlined,
              text: pay?.period.label ?? '급여',
            ),
            const SizedBox(height: 8),
            if (pay != null)
              _amount(context, pay.amount)
            else if (words == null)
              _BlankValue(blank)
            else
              Text(
                AppUtils.keepWords(words),
                semanticsLabel: words,
                style: TextStyle(
                  color: colors.text,
                  fontSize: words.length <= 24 ? 20 : 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.2,
                  height: 1.45,
                ),
              ),
            if (pay != null) ...[
              for (final line in [
                [?brief.payConverted, ...notes].join(' · '),
                ?(pay.text ?? pay.exact),
              ])
                if (line.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      line,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ),
            ],
            if (brief.payOtherwise case final words?)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: JobDetailCaution(JobText.inText(words), fontSize: 13.5),
              ),
          ],
        ),
      ),
    );
  }

  /// `280~320만원` with the number standing out from its unit.
  Widget _amount(BuildContext context, String amount) {
    final spans = <TextSpan>[];
    amount.splitMapJoin(
      _digits,
      onMatch: (match) {
        spans.add(
          TextSpan(
            text: match[0],
            style: const TextStyle(fontSize: 32, letterSpacing: -.8),
          ),
        );
        return '';
      },
      onNonMatch: (text) {
        if (text.isNotEmpty) spans.add(TextSpan(text: text));
        return '';
      },
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(children: spans),
        style: TextStyle(
          color: context.colors.text,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -.3,
          height: 1.2,
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    required this.spokenNote,
    required this.picture,
    required this.caution,
    required this.blank,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// Null when the posting does not say.
  final String? value;
  final String? note;

  /// What a screen reader says for [note], when it is not the same.
  final String? spokenNote;

  /// The answer drawn, under the words.
  final Widget? picture;

  /// That the posting's text says something else.
  final String? caution;
  final _Blank blank;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = this.value;
    final note = this.note;
    return Semantics(
      button: onTap != null,
      label: [
        label,
        value ?? blank.words,
        ?(spokenNote ?? note),
        ?caution,
      ].join(', '),
      onTapHint: onTap == null ? null : '자세히 보기',
      excludeSemantics: true,
      onTap: onTap,
      child: _Tile(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Label(icon: icon, text: label),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colors.disabled,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (value == null)
              _BlankValue(blank)
            else
              Text(
                AppUtils.keepWords(value),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.3,
                ),
              ),
            if (note != null) ...[
              const SizedBox(height: 3),
              Text(
                AppUtils.keepWords(note),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
            if (picture != null) ...[const SizedBox(height: 10), picture!],
            if (caution case final caution?) ...[
              const SizedBox(height: 8),
              JobDetailCaution(caution, fontSize: 12.5, maxLines: 4),
            ],
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: context.colors.muted, applyTextScaling: true),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
      ),
    ],
  );
}

/// Why an answer is not there.
enum _Blank {
  loading('불러오는 중'),

  /// The posting leaves it out, and the page says so.
  missing('공고에 없음'),

  /// The original may have it: this is only a summary of it.
  elsewhere('원문에서 확인'),
  unknown('확인하지 못했어요');

  const _Blank(this.words);

  final String words;
}

class _BlankValue extends StatelessWidget {
  const _BlankValue(this.blank);

  final _Blank blank;

  @override
  Widget build(BuildContext context) => blank == _Blank.loading
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: SkeletonBox(
            height: 18,
            width: 72,
            color: context.colors.border,
          ),
        )
      : Text(
          blank.words,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        );
}
