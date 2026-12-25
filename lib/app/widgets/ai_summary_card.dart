import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// Content AI wrote from a posting, marked as such and with a note to check
/// the source before acting on it.
class AiSummaryCard extends StatelessWidget {
  const AiSummaryCard({super.key, required this.body, this.disclaimer});

  final Widget body;

  /// What to check, and where, before relying on it.
  final String? disclaimer;

  @override
  Widget build(BuildContext context) {
    final disclaimer = this.disclaimer;
    return AiSummaryFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: context.colors.accent,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'AI로 정리했어요',
                  style: TextStyle(
                    color: context.colors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          body,
          if (disclaimer != null) ...[
            const SizedBox(height: 18),
            Text(
              disclaimer,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                height: 1.6,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The tinted box AI content sits in, also while it loads or fails.
class AiSummaryFrame extends StatelessWidget {
  const AiSummaryFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: context.colors.accentSurface,
      border: Border.all(color: context.colors.accent.withAlpha(45)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}
