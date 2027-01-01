import 'dart:async';

import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_track.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// On a posting's page: the days that follow from applying, and whether they
/// do. Saying so puts it among their applications.
class PostingCandidacy extends StatelessWidget {
  const PostingCandidacy(this.posting, {super.key});

  final JobPosting posting;

  @override
  Widget build(BuildContext context) {
    final book = Get.find<CandidacyBook>();
    return Obx(() {
      final colors = context.colors;
      final id = posting.id;
      final own = book.candidacies.value[id];
      final posted = posting.selectionSchedule ?? SelectionSchedule.none;
      final standing = own == null && posted.isEmpty
          ? null
          : book.standingOf(
              own ?? Candidacy(postingId: id, schedule: posted),
              book.today,
              posting: posting,
            );
      void open() =>
          unawaited(CandidacySheet.show(context, id, isOverPosting: true));
      void say(bool hasApplied) {
        if (own == null) {
          unawaited(CandidacyActions.add(posting, hasApplied: hasApplied));
        } else if (hasApplied && !own.hasApplied) {
          unawaited(CandidacyActions.markApplied(id));
        } else {
          book.setApplied(id, hasApplied);
        }
      }

      return Material(
        color: colors.subtleSurface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Heading(
                words: own == null ? null : standing?.words,
                onOpen: own == null ? null : open,
              ),
              AppAnimatedSize(
                child: standing == null
                    ? const SizedBox(width: double.infinity, height: 10)
                    : Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 16),
                        child: InkWell(
                          onTap: own == null ? null : open,
                          child: CandidacyTrack(standing),
                        ),
                      ),
              ),
              if (own == null && posting.isClosed)
                _QuietButton(label: '지원했어요', onTap: () => say(true))
              else
                AppSegmentedControl<bool?>(
                  segments: const [
                    AppSegment(value: false, label: '준비 중'),
                    AppSegment(value: true, label: '지원했어요'),
                  ],
                  selected: own?.hasApplied,
                  onSelected: (value) => say(value!),
                ),
              if (own == null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _Note(
                    posting.isClosed
                        ? '누르면 발표와 면접 날을 캘린더에서 볼 수 있어요'
                        : '고르면 마감부터 최종 발표까지 캘린더에서 볼 수 있어요',
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.words, required this.onOpen});

  /// Where they stand, once it is among their applications.
  final String? words;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = Text(
      '지원 일정',
      style: TextStyle(
        color: colors.text,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
        height: 1.4,
      ),
    );
    final onOpen = this.onOpen;
    if (onOpen == null) return Semantics(header: true, child: title);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onOpen,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              title,
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: words),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: colors.icon,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: colors.violet,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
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
    style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.45),
  );
}

class _QuietButton extends StatelessWidget {
  const _QuietButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: colors.text,
        backgroundColor: colors.mutedSurface,
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Asked once somebody was at the posting itself, which is where one applies
/// and which tells nothing of what they did there.
class AppliedQuestion extends StatelessWidget {
  const AppliedQuestion({super.key, required this.onAnswer});

  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget button(String label, {required bool hasApplied}) => TextButton(
      onPressed: () => onAnswer(hasApplied),
      style: TextButton.styleFrom(
        foregroundColor: hasApplied ? AppColors.white : colors.secondaryText,
        backgroundColor: hasApplied ? colors.calendarViolet : null,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label),
    );
    final question = Text(
      '지원하고 오셨어요?',
      style: TextStyle(
        color: colors.text,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
        height: 1.4,
      ),
    );
    final buttons = [
      button('아직이에요', hasApplied: false),
      const SizedBox(width: 4),
      button('지원했어요', hasApplied: true),
    ];
    return Semantics(
      container: true,
      liveRegion: true,
      child: stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                question,
                Wrap(children: buttons),
              ],
            )
          : Row(
              children: [
                Expanded(child: question),
                ...buttons,
              ],
            ),
    );
  }
}
