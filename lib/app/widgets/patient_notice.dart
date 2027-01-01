import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:duty_it/app/widgets/warning_card.dart';
import 'package:flutter/material.dart';

/// Points out what could tell who a patient is, as it is written, with a way
/// to cover it. What is written may be seen by others.
class PatientNotice extends StatelessWidget {
  const PatientNotice(
    this.text, {
    super.key,
    required this.onCover,
    this.margin = EdgeInsets.zero,
  });

  final String text;

  /// Takes the text without what could tell.
  final ValueChanged<String> onCover;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final words = PatientWords.of(text);
    if (words.isEmpty) return const SizedBox.shrink();
    return WarningCard(
      title: '환자를 알아볼 수 있는 정보 같아요',
      note: words.summary,
      action: '가려서 적기',
      onAction: () => onCover(words.covered),
      margin: margin,
    );
  }
}
