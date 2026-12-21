import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';

/// Asks in a sheet before the assistant goes ahead with something: true when
/// the user said to.
Future<bool> showAssistantConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData? icon,
}) async {
  if (!context.mounted) return false;
  final answer = await showDuitBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    builder: (sheetContext) => _ConfirmSheet(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      icon: icon,
    ),
  );
  return answer == true;
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final icon = this.icon;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (icon != null) ...[
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: colors.accentSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 24, color: colors.accent),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: colors.secondary,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: CardButton(
                    label: '취소',
                    height: 52,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CardButton(
                    label: confirmLabel,
                    height: 52,
                    tone: CardButtonTone.accent,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
