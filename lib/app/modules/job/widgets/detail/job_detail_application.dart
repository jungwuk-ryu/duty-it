import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_application.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:duty_it/app/widgets/fact_chip.dart';
import 'package:duty_it/app/widgets/phone_row.dart';
import 'package:flutter/material.dart';

/// How to apply and what follows, then whom to ask about the rest.
class JobDetailApplication extends StatelessWidget {
  const JobDetailApplication({
    super.key,
    required this.application,
    this.isClosed = false,
    required this.note,
    required this.toAsk,
    this.inDoubt = const [],
    this.isWhole = true,
    required this.phone,
    required this.phoneOwner,
    required this.fax,
    required this.onCall,
    this.candidacy,
  });

  final JobApplication application;

  /// Whether it is too late to apply.
  final bool isClosed;

  /// What the employer adds at the end.
  final String? note;

  /// What the posting leaves out.
  final List<String> toAsk;

  /// What the posting tells in two ways.
  final List<String> inDoubt;

  /// Whether the page has all of the posting, and not a summary of it.
  final bool isWhole;
  final String? phone;

  /// Whose [phone] it is, when it is not the employer's own.
  final String? phoneOwner;
  final String? fax;
  final ValueChanged<String> onCall;

  /// Whether they apply, and the days that follow.
  final Widget? candidacy;

  @override
  Widget build(BuildContext context) {
    final JobApplication(
      :channels,
      :how,
      :steps,
      :stepsText,
      :documents,
      :documentsText,
    ) = application;
    final blocks = <Widget>[
      if (channels.length > 1 || how != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (channels.length > 1)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final channel in channels)
                    FactChip(icon: _channelIcon(channel), text: channel),
                ],
              ),
            if (channels.length > 1 && how != null) const SizedBox(height: 10),
            if (how != null)
              SelectionArea(child: ExpandableText(how, lines: 6)),
          ],
        ),
      if (steps.isNotEmpty || stepsText != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JobDetailSubtitle(steps.length == 1 ? '전형 방법' : '전형 순서'),
            if (steps.isNotEmpty) _Steps(steps),
            if (steps.isNotEmpty && stepsText != null)
              const SizedBox(height: 10),
            if (stepsText != null) ExpandableText(stepsText, lines: 4),
          ],
        ),
      ?candidacy,
      if (documents.isNotEmpty || documentsText != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JobDetailSubtitle('준비할 서류'),
            if (documents.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final paper in documents) FactChip(text: paper),
                ],
              ),
            if (documents.isNotEmpty && documentsText != null)
              const SizedBox(height: 10),
            if (documentsText != null) ExpandableText(documentsText, lines: 4),
          ],
        ),
      if (note case final note?)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JobDetailSubtitle('공고에 덧붙인 말'),
            SelectionArea(child: ExpandableText(note, lines: 4)),
          ],
        ),
      if (toAsk.isNotEmpty ||
          inDoubt.isNotEmpty ||
          phone != null ||
          fax != null)
        _Ask(
          toAsk: toAsk,
          inDoubt: inDoubt,
          isWhole: isWhole,
          phone: phone,
          phoneOwner: phoneOwner,
          fax: fax,
          onCall: onCall,
        ),
    ];
    return JobDetailSection(
      part: JobDetailPart.application,
      headline: isClosed ? '모집이 끝난 공고예요' : application.headline,
      child: blocks.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, block) in blocks.indexed) ...[
                  if (index > 0) const SizedBox(height: 24),
                  block,
                ],
              ],
            ),
    );
  }

  static IconData? _channelIcon(String channel) => switch (channel) {
    '채용 홈페이지' => Icons.language_rounded,
    '이메일' => Icons.mail_outline_rounded,
    '팩스' => Icons.fax_outlined,
    '우편' => Icons.markunread_mailbox_outlined,
    '방문' => Icons.directions_walk_rounded,
    _ => null,
  };
}

/// `서류 › 면접 › 신체검사`
class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: steps.join(', 다음 '),
      excludeSemantics: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (index, step) in steps.indexed)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (steps.length > 1) ...[
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.mutedSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    step,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
                if (index + 1 < steps.length) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.disabled,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// What the posting leaves open, next to the number to ask it at.
class _Ask extends StatelessWidget {
  const _Ask({
    required this.toAsk,
    required this.inDoubt,
    required this.isWhole,
    required this.phone,
    required this.phoneOwner,
    required this.fax,
    required this.onCall,
  });

  final List<String> toAsk;
  final List<String> inDoubt;
  final bool isWhole;
  final String? phone;
  final String? phoneOwner;
  final String? fax;
  final ValueChanged<String> onCall;

  String get _title => switch ((toAsk.isEmpty, inDoubt.isEmpty)) {
    (false, false) => '확인이 필요한 내용이에요',
    (true, false) => '공고 안에서 서로 달라요',
    _ when isWhole => '공고에 없는 내용이에요',
    _ => '여기에는 없는 내용이에요',
  };

  String get _advice => switch (phone) {
    _ when !isWhole && toAsk.isNotEmpty => '지원하기 전에 공고 원문을 확인해 보세요.',
    null => '지원하기 전에 확인해 보세요.',
    _ => '지원하기 전에 물어보세요.',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final phone = this.phone;
    final fax = this.fax;
    final questions = [
      ...toAsk,
      for (final item in inDoubt)
        toAsk.isEmpty ? item : '$item (공고 안에서 서로 달라요)',
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (questions.isNotEmpty) ...[
              Text(
                _title,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _advice,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              for (final (index, question) in questions.indexed)
                Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 0 : 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.help_outline_rounded,
                          size: 18,
                          color: colors.icon,
                          applyTextScaling: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          question,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (questions.isNotEmpty && (phone != null || fax != null))
              Divider(height: 33, thickness: 1, color: colors.border),
            if (phone != null)
              PhoneRow(
                label: phoneOwner ?? '문의 전화',
                phone: phone,
                onCall: () => onCall(phone),
              ),
            if (fax != null)
              Padding(
                padding: EdgeInsets.only(top: phone == null ? 0 : 12),
                child: SelectableText(
                  '팩스 $fax',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
