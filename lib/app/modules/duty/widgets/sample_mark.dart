import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// Tells that what it stands on is nobody's roster.
class SampleMark extends StatelessWidget {
  const SampleMark({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.text,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(
        '예시',
        style: TextStyle(
          color: context.colors.surface,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1.4,
        ),
      ),
    ),
  );
}
