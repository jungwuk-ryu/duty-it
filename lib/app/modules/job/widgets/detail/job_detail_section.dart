import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';

/// The parts of a posting's page that its first answers lead to.
enum JobDetailPart {
  hours('근무 시간'),
  duties('하는 일'),
  requirements('지원 자격'),
  terms('복지·처우'),
  place('위치'),
  application('지원 방법');

  const JobDetailPart(this.label);

  final String label;
}

/// A part of the page: what it is about in small print, the answer in a
/// sentence, and then the rest of it.
class JobDetailSection extends StatelessWidget {
  const JobDetailSection({
    super.key,
    required this.part,
    required this.headline,
    this.spoken,
    this.child,
  });

  final JobDetailPart part;
  final String headline;

  /// What a screen reader says for [headline], when it is not the same.
  final String? spoken;

  /// Null when the headline says it all.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final child = this.child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          label: '${part.label}, ${spoken ?? headline}',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                part.label,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppUtils.keepWords(headline),
                style: TextStyle(
                  color: colors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (child != null) ...[const SizedBox(height: 18), child],
      ],
    );
  }
}

/// A caution next to an answer: that the posting's text says something else,
/// or what the answer leaves open.
class JobDetailCaution extends StatelessWidget {
  const JobDetailCaution(
    this.text, {
    super.key,
    this.fontSize = 14,
    this.maxLines,
  });

  final String text;
  final double fontSize;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: fontSize * .17),
          child: Icon(
            Icons.info_outline_rounded,
            size: fontSize + 1.5,
            color: colors.icon,
            applyTextScaling: true,
          ),
        ),
        SizedBox(width: fontSize * .35),
        Expanded(
          child: Text(
            AppUtils.keepWords(text),
            semanticsLabel: text,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// A smaller title inside a [JobDetailSection].
class JobDetailSubtitle extends StatelessWidget {
  const JobDetailSubtitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        color: context.colors.secondaryText,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
    ),
  );
}
